#import "NBBarrageController.h"

#import <UIKit/UIKit.h>
#include <math.h>
#import <objc/message.h>

#import "NBBridgeTransport.h"
#import "NBNotificationEvent.h"

static const NSUInteger NBMaximumQueuedEvents = 40;
static const NSUInteger NBMaximumRecentEventIdentifiers = 128;
static const CGFloat NBBarragePointsPerSecond = 120.0;
static const CGFloat NBBarrageFollowingSpacing = 28.0;
static NSString *const NBWindowDiagnosticSuiteName = @"com.xcode.notificationbridge";

static BOOL NBIsSpringBoardProcess(void) {
    return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
}

static void NBRecordWindowDiagnostic(NSDictionary<NSString *, id> *values) {
    NSMutableDictionary<NSString *, id> *snapshot = [values mutableCopy];
    snapshot[@"timestamp"] = [NSDate date];
    NSUserDefaults *defaults = [[NSUserDefaults alloc]
        initWithSuiteName:NBWindowDiagnosticSuiteName];
    [defaults setObject:snapshot forKey:@"lastWindowSnapshot"];
    [defaults synchronize];
}

@interface UIApplication (NBPrivateInterfaceOrientation)
- (UIInterfaceOrientation)activeInterfaceOrientation;
- (NSInteger)_frontMostAppOrientation;
@end

@interface UIScreen (NBPrivateInterfaceOrientation)
- (NSInteger)_interfaceOrientation;
@end

@interface NBBarrageRootViewController : UIViewController
@end

@implementation NBBarrageRootViewController

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    UIApplication *application = UIApplication.sharedApplication;
    if ([application respondsToSelector:@selector(activeInterfaceOrientation)]) {
        UIInterfaceOrientation orientation = [application activeInterfaceOrientation];
        if (orientation != UIInterfaceOrientationUnknown) {
            return orientation;
        }
    }
    return UIInterfaceOrientationPortrait;
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

@end

@interface NBPassthroughWindow : UIWindow
@property (nonatomic, assign) UIInterfaceOrientation resolvedInterfaceOrientation;
- (BOOL)synchronizeWithCurrentInterfaceOrientation;
@end

@implementation NBPassthroughWindow

- (instancetype)init {
    UIWindowScene *windowScene = nil;
    UIWindowScene *fallbackWindowScene = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class]) {
                UIWindowScene *candidate = (UIWindowScene *)scene;
                if (fallbackWindowScene == nil) {
                    fallbackWindowScene = candidate;
                }
                NSString *persistentIdentifier = candidate.session.persistentIdentifier;
                NSLog(@"[NotificationBridge] barrage event=scene-candidate class=%@ persistentIdentifier=%@ bounds=%@ orientation=%ld",
                      NSStringFromClass(candidate.class),
                      persistentIdentifier,
                      NSStringFromCGRect(candidate.coordinateSpace.bounds),
                      (long)candidate.interfaceOrientation);
                // SpringBoard's main scene is composited below the foreground
                // application. The super-high system aperture scene is the
                // verified scene that can present the barrage above it.
                if ([persistentIdentifier isEqualToString:@"SuperHighLevelSystemAperture"] ||
                    [NSStringFromClass(candidate.class) isEqualToString:@"SBSystemApertureCurtainWindowScene"]) {
                    windowScene = candidate;
                    break;
                }
            }
        }
    }
    if (windowScene == nil) {
        windowScene = fallbackWindowScene;
    }

    if (windowScene != nil) {
        self = [super initWithWindowScene:windowScene];
    } else {
        self = [super initWithFrame:UIScreen.mainScreen.bounds];
    }
    if (self) {
        [self synchronizeWithCurrentInterfaceOrientation];
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return NO;
}

- (BOOL)synchronizeWithCurrentInterfaceOrientation {
    UIApplication *application = UIApplication.sharedApplication;
    UIScreen *screen = UIScreen.mainScreen;
    UIInterfaceOrientation activeOrientation = UIInterfaceOrientationUnknown;
    NSInteger frontMostOrientation = UIInterfaceOrientationUnknown;
    NSInteger screenOrientation = UIInterfaceOrientationUnknown;

    if ([application respondsToSelector:@selector(activeInterfaceOrientation)]) {
        activeOrientation = [application activeInterfaceOrientation];
    }
    if ([application respondsToSelector:@selector(_frontMostAppOrientation)]) {
        frontMostOrientation = [application _frontMostAppOrientation];
    }
    if ([screen respondsToSelector:@selector(_interfaceOrientation)]) {
        screenOrientation = [screen _interfaceOrientation];
    }

    BOOL physicalLandscape = CGRectGetWidth(screen.bounds) > CGRectGetHeight(screen.bounds);
    UIInterfaceOrientation resolvedOrientation = activeOrientation;
    if (physicalLandscape && !UIInterfaceOrientationIsLandscape(resolvedOrientation)) {
        if (UIInterfaceOrientationIsLandscape((UIInterfaceOrientation)frontMostOrientation)) {
            resolvedOrientation = (UIInterfaceOrientation)frontMostOrientation;
        } else if (UIInterfaceOrientationIsLandscape((UIInterfaceOrientation)screenOrientation)) {
            resolvedOrientation = (UIInterfaceOrientation)screenOrientation;
        }
    } else if (!physicalLandscape && !UIInterfaceOrientationIsPortrait(resolvedOrientation)) {
        if (UIInterfaceOrientationIsPortrait((UIInterfaceOrientation)frontMostOrientation)) {
            resolvedOrientation = (UIInterfaceOrientation)frontMostOrientation;
        } else if (UIInterfaceOrientationIsPortrait((UIInterfaceOrientation)screenOrientation)) {
            resolvedOrientation = (UIInterfaceOrientation)screenOrientation;
        }
    }

    CGFloat angle = 0.0;
    switch (resolvedOrientation) {
        case UIInterfaceOrientationPortrait:
            angle = 0.0;
            break;
        case UIInterfaceOrientationPortraitUpsideDown:
            angle = M_PI;
            break;
        case UIInterfaceOrientationLandscapeLeft:
            angle = 90.0 * M_PI / 180.0;
            break;
        case UIInterfaceOrientationLandscapeRight:
            angle = 270.0 * M_PI / 180.0;
            break;
        default:
            NSLog(@"[NotificationBridge] barrage event=window-orientation-skip active=%ld frontMost=%ld screen=%ld physicalLandscape=%@ screenBounds=%@",
                  (long)activeOrientation,
                  (long)frontMostOrientation,
                  (long)screenOrientation,
                  physicalLandscape ? @"yes" : @"no",
                  NSStringFromCGRect(screen.bounds));
            return NO;
    }

    self.resolvedInterfaceOrientation = resolvedOrientation;
    self.transform = CGAffineTransformMakeRotation(angle);
    self.frame = screen.bounds;
    NSLog(@"[NotificationBridge] barrage event=window-orientation active=%ld frontMost=%ld screen=%ld resolved=%ld angle=%.3f scene=%@ frame=%@ bounds=%@ screenBounds=%@",
          (long)activeOrientation,
          (long)frontMostOrientation,
          (long)screenOrientation,
          (long)resolvedOrientation,
          angle,
          self.windowScene,
          NSStringFromCGRect(self.frame),
          NSStringFromCGRect(self.bounds),
          NSStringFromCGRect(screen.bounds));
    return YES;
}

@end


@interface NBActiveBarrageItem : NSObject
@property (nonatomic, strong) UILabel *label;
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
@property (nonatomic, strong, nullable) UIWindow *overlayWindow;
@property (nonatomic, weak, nullable) UIWindow *foregroundHostWindow;
@property (nonatomic, strong, nullable) UIView *foregroundOverlayView;
@property (nonatomic, assign) BOOL usesOrientationAwareSystemWindow;
@property (nonatomic, assign) BOOL usesForegroundApplicationView;
@property (nonatomic, assign) BOOL loggedWindowTopology;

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
        NSLog(@"[NotificationBridge] barrage event=app-view-skip reason=no-host-window process=%@",
              NSProcessInfo.processInfo.processName);
        return nil;
    }
    if (CGRectGetWidth(hostWindow.bounds) <= CGRectGetHeight(hostWindow.bounds)) {
        NSLog(@"[NotificationBridge] barrage event=app-view-skip reason=host-not-landscape process=%@ hostBounds=%@",
              NSProcessInfo.processInfo.processName,
              NSStringFromCGRect(hostWindow.bounds));
        return nil;
    }

    if (self.foregroundHostWindow == hostWindow &&
        self.foregroundOverlayView.superview == hostWindow) {
        self.foregroundOverlayView.frame = hostWindow.bounds;
        [hostWindow bringSubviewToFront:self.foregroundOverlayView];
        self.usesForegroundApplicationView = YES;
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
    self.usesForegroundApplicationView = YES;
    self.usesOrientationAwareSystemWindow = NO;
    NSLog(@"[NotificationBridge] barrage event=app-view-prepared process=%@ hostClass=%@ scene=%@ hostFrame=%@ hostBounds=%@ overlayFrame=%@",
          NSProcessInfo.processInfo.processName,
          NSStringFromClass(hostWindow.class),
          hostWindow.windowScene,
          NSStringFromCGRect(hostWindow.frame),
          NSStringFromCGRect(hostWindow.bounds),
          NSStringFromCGRect(overlayView.frame));
    return overlayView;
}

- (void)prepareOverlayWindow {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self prepareOverlayWindow];
        });
        return;
    }
    if (!NBIsSpringBoardProcess()) {
        return;
    }

    CGRect screenBounds = UIScreen.mainScreen.bounds;
    if (self.overlayWindow == nil) {
        UIWindow *window = nil;
        BOOL passThroughClassAvailable = NO;
        BOOL passThroughInitializerAvailable = NO;
        SEL initializer = NULL;

        Class passThroughWindowClass = NSClassFromString(@"SBFTouchPassThroughWindow");
        initializer = @selector(initWithFrame:);
        passThroughClassAvailable = passThroughWindowClass != Nil;
        passThroughInitializerAvailable = passThroughClassAvailable &&
            [passThroughWindowClass instancesRespondToSelector:initializer];
        if (passThroughInitializerAvailable) {
            @try {
                typedef id (*NBSystemWindowInitializer)(id, SEL, CGRect);
                NBSystemWindowInitializer initializeWindow =
                    (NBSystemWindowInitializer)objc_msgSend;
                window = initializeWindow([passThroughWindowClass alloc],
                                          initializer,
                                          screenBounds);
                self.usesOrientationAwareSystemWindow = window != nil;
                if (window != nil) {
                    NBBarrageRootViewController *rootViewController =
                        [[NBBarrageRootViewController alloc] init];
                    rootViewController.view.backgroundColor = UIColor.clearColor;
                    window.rootViewController = rootViewController;
                    [rootViewController setNeedsUpdateOfSupportedInterfaceOrientations];
                }
            } @catch (NSException *exception) {
                NSLog(@"[NotificationBridge] barrage event=system-window-fallback class=%@ exception=%@ reason=%@",
                      NSStringFromClass(passThroughWindowClass),
                      exception.name,
                      exception.reason);
                window = nil;
                self.usesOrientationAwareSystemWindow = NO;
            }
        }

        if (window == nil) {
            window = [[NBPassthroughWindow alloc] init];
            window.frame = screenBounds;
            self.usesOrientationAwareSystemWindow = NO;
        }
        window.backgroundColor = UIColor.clearColor;
        window.clipsToBounds = YES;
        window.userInteractionEnabled = NO;
        window.windowLevel = UIWindowLevelAlert - 1.0;
        self.overlayWindow = window;
        window.hidden = NO;
        NSLog(@"[NotificationBridge] barrage event=window-prepared class=%@ orientationAware=%@ scene=%@ frame=%@ bounds=%@ level=%.0f",
              NSStringFromClass(window.class),
              self.usesOrientationAwareSystemWindow ? @"yes" : @"no",
              window.windowScene,
              NSStringFromCGRect(window.frame),
              NSStringFromCGRect(window.bounds),
              window.windowLevel);
        NBRecordWindowDiagnostic(@{
            @"phase": @"window-prepared",
            @"passThroughClassAvailable": @(passThroughClassAvailable),
            @"passThroughInitializerAvailable": @(passThroughInitializerAvailable),
            @"passThroughInitializer": initializer == NULL ? @"" : NSStringFromSelector(initializer),
            @"windowClass": NSStringFromClass(window.class),
            @"orientationAware": @(self.usesOrientationAwareSystemWindow),
            @"windowSceneClass": window.windowScene == nil ? @"" : NSStringFromClass(window.windowScene.class),
            @"windowFrame": NSStringFromCGRect(window.frame),
            @"windowBounds": NSStringFromCGRect(window.bounds),
            @"screenBounds": NSStringFromCGRect(screenBounds),
            @"rootViewControllerClass": window.rootViewController == nil ? @"" : NSStringFromClass(window.rootViewController.class)
        });
    }
}

- (UIWindow *)preparedOverlayWindow {
    [self prepareOverlayWindow];
    if (self.overlayWindow == nil) {
        return nil;
    }
    if (!self.usesOrientationAwareSystemWindow &&
        [self.overlayWindow isKindOfClass:NBPassthroughWindow.class]) {
        [(NBPassthroughWindow *)self.overlayWindow synchronizeWithCurrentInterfaceOrientation];
    } else {
        [self.overlayWindow setNeedsLayout];
        [self.overlayWindow layoutIfNeeded];
    }
    return self.overlayWindow;
}

- (UIView *)preparedOverlayHostView {
    if (!NBIsSpringBoardProcess()) {
        return [self prepareForegroundOverlayView];
    }

    UIWindow *window = [self preparedOverlayWindow];
    if (window == nil) {
        return nil;
    }
    return self.usesOrientationAwareSystemWindow &&
        window.rootViewController.view != nil
        ? window.rootViewController.view
        : window;
}

- (NSString *)displayTextForEvent:(NBNotificationEvent *)event {
    NSString *sender = event.title.length > 0 ? event.title : event.appDisplayName;
    if (event.message.length == 0) {
        return [NSString stringWithFormat:@"%@ · %@", event.appDisplayName, sender];
    }
    return [NSString stringWithFormat:@"%@ · %@：%@",
                                      event.appDisplayName,
                                      sender,
                                      event.message];
}

- (void)logWindowTopologyForEventIdentifier:(NSString *)eventIdentifier {
    if (self.loggedWindowTopology) {
        return;
    }
    self.loggedWindowTopology = YES;

    UIScreen *screen = UIScreen.mainScreen;
    NSLog(@"[NotificationBridge] barrage event=topology-screen id=%@ bounds=%@ coordinateBounds=%@ fixedBounds=%@ nativeBounds=%@ scale=%.2f nativeScale=%.2f",
          eventIdentifier,
          NSStringFromCGRect(screen.bounds),
          NSStringFromCGRect(screen.coordinateSpace.bounds),
          NSStringFromCGRect(screen.fixedCoordinateSpace.bounds),
          NSStringFromCGRect(screen.nativeBounds),
          screen.scale,
          screen.nativeScale);

    NSArray<NSString *> *orientationAwareWindowClassNames = @[
        @"SBFTouchPassThroughWindow",
        @"SBFWindow",
        @"SBWindow",
        @"SBTransientOverlayWindow",
        @"SBSecureMainScreenActiveInterfaceOrientationWindow"
    ];
    NSArray<NSString *> *orientationAwareWindowSelectorNames = @[
        @"initWithScreen:debugName:",
        @"initWithScreen:debugName:rootViewController:",
        @"activeInterfaceOrientation",
        @"_shouldControlAutorotation",
        @"_canAffectStatusBarAppearance"
    ];
    for (NSString *className in orientationAwareWindowClassNames) {
        Class windowClass = NSClassFromString(className);
        NSMutableArray<NSString *> *availableSelectors = [NSMutableArray array];
        if (windowClass != Nil) {
            for (NSString *selectorName in orientationAwareWindowSelectorNames) {
                SEL selector = NSSelectorFromString(selectorName);
                if ([windowClass instancesRespondToSelector:selector]) {
                    [availableSelectors addObject:selectorName];
                }
            }
        }
        NSLog(@"[NotificationBridge] barrage event=topology-class id=%@ class=%@ available=%@ selectors=%@",
              eventIdentifier,
              className,
              windowClass == Nil ? @"no" : @"yes",
              availableSelectors);
    }

    NSUInteger sceneIndex = 0;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        NSArray<UIWindow *> *windows = windowScene.windows;
        NSLog(@"[NotificationBridge] barrage event=topology-scene id=%@ index=%lu class=%@ persistentIdentifier=%@ activation=%ld orientation=%ld coordinateBounds=%@ windows=%lu",
              eventIdentifier,
              (unsigned long)sceneIndex,
              NSStringFromClass(windowScene.class),
              windowScene.session.persistentIdentifier,
              (long)windowScene.activationState,
              (long)windowScene.interfaceOrientation,
              NSStringFromCGRect(windowScene.coordinateSpace.bounds),
              (unsigned long)windows.count);

        NSUInteger windowIndex = 0;
        for (UIWindow *candidate in windows) {
            NSLog(@"[NotificationBridge] barrage event=topology-window id=%@ sceneIndex=%lu windowIndex=%lu class=%@ frame=%@ bounds=%@ level=%.0f hidden=%@ alpha=%.2f key=%@ root=%@",
                  eventIdentifier,
                  (unsigned long)sceneIndex,
                  (unsigned long)windowIndex,
                  NSStringFromClass(candidate.class),
                  NSStringFromCGRect(candidate.frame),
                  NSStringFromCGRect(candidate.bounds),
                  candidate.windowLevel,
                  candidate.hidden ? @"yes" : @"no",
                  candidate.alpha,
                  candidate.keyWindow ? @"yes" : @"no",
                  NSStringFromClass(candidate.rootViewController.class));
            windowIndex += 1;
        }
        sceneIndex += 1;
    }
}

- (void)displayNextEventIfPossible {
    NSAssert([NSThread isMainThread], @"Barrage UI must be updated on the main thread");

    if (self.queuedEvents.count == 0) {
        return;
    }

    NBNotificationEvent *event = self.queuedEvents.firstObject;
    [self.queuedEvents removeObjectAtIndex:0];

    CGRect currentScreenBounds = UIScreen.mainScreen.bounds;
    BOOL landscape = CGRectGetWidth(currentScreenBounds) > CGRectGetHeight(currentScreenBounds);
    NSLog(@"[NotificationBridge] barrage event=orientation id=%@ landscape=%@ screenBounds=%@",
          event.eventIdentifier,
          landscape ? @"yes" : @"no",
          NSStringFromCGRect(currentScreenBounds));
    if (!landscape) {
        NSLog(@"[NotificationBridge] barrage event=skip id=%@ reason=not-landscape",
              event.eventIdentifier);
        [self displayNextEventIfPossible];
        return;
    }

    [self logWindowTopologyForEventIdentifier:event.eventIdentifier];

    UIView *rootView = [self preparedOverlayHostView];
    UIWindow *window = self.usesForegroundApplicationView
        ? self.foregroundHostWindow
        : self.overlayWindow;
    if (rootView == nil || window == nil) {
        NSLog(@"[NotificationBridge] barrage event=drop id=%@ reason=no-overlay-host",
              event.eventIdentifier);
        [self displayNextEventIfPossible];
        return;
    }
    UIScreen *screen = UIScreen.mainScreen;
    CGRect screenBounds = screen.bounds;

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = [self displayTextForEvent:event];
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    label.numberOfLines = 1;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOpacity = 0.85;
    label.layer.shadowRadius = 2.0;
    label.layer.shadowOffset = CGSizeMake(0.0, 1.0);

    CGFloat maximumTextWidth = CGRectGetWidth(screenBounds) * 0.72;
    CGSize textSize = [label sizeThatFits:CGSizeMake(maximumTextWidth, 30.0)];
    CGFloat labelWidth = MIN(MAX(textSize.width, 120.0), maximumTextWidth);
    CGFloat labelHeight = 30.0;
    CGFloat screenCenterY = MAX(44.0, CGRectGetHeight(screenBounds) * 0.16) + labelHeight * 0.5;
    CGPoint screenStart = CGPointMake(CGRectGetWidth(screenBounds) + 24.0 + labelWidth * 0.5,
                                      screenCenterY);
    CGPoint screenEnd = CGPointMake(-24.0 - labelWidth * 0.5, screenCenterY);

    id<UICoordinateSpace> screenCoordinateSpace = screen.coordinateSpace;
    id<UICoordinateSpace> fixedCoordinateSpace = screen.fixedCoordinateSpace;
    CGRect fixedBounds = fixedCoordinateSpace.bounds;
    CGPoint fixedStart = CGPointZero;
    CGPoint fixedEnd = CGPointZero;
    CGPoint localStart = CGPointZero;
    CGPoint localEnd = CGPointZero;
    CGFloat textAngle = 0.0;
    BOOL directLandscapeCanvas = (self.usesForegroundApplicationView ||
                                  self.usesOrientationAwareSystemWindow) &&
        CGRectGetWidth(rootView.bounds) > CGRectGetHeight(rootView.bounds);

    if (self.usesForegroundApplicationView && !directLandscapeCanvas) {
        NSLog(@"[NotificationBridge] barrage event=drop id=%@ reason=foreground-host-not-landscape hostBounds=%@",
              event.eventIdentifier,
              NSStringFromCGRect(rootView.bounds));
        [self.foregroundOverlayView removeFromSuperview];
        self.foregroundOverlayView = nil;
        self.foregroundHostWindow = nil;
        self.usesForegroundApplicationView = NO;
        [self displayNextEventIfPossible];
        return;
    }

    if (directLandscapeCanvas) {
        CGFloat canvasCenterY = MAX(44.0, CGRectGetHeight(rootView.bounds) * 0.16) +
            labelHeight * 0.5;
        localStart = CGPointMake(CGRectGetMaxX(rootView.bounds) + 24.0 + labelWidth * 0.5,
                                 canvasCenterY);
        localEnd = CGPointMake(CGRectGetMinX(rootView.bounds) - 24.0 - labelWidth * 0.5,
                               canvasCenterY);

        NBActiveBarrageItem *previousItem = self.activeBarrageItems.lastObject;
        if (previousItem.label.superview == rootView) {
            CFTimeInterval now = CACurrentMediaTime();
            CGFloat elapsedDistance = NBBarragePointsPerSecond *
                MAX(0.0, now - previousItem.startTime);
            CGFloat previousCenterX = MAX(previousItem.endX,
                                          previousItem.startX - elapsedDistance);
            CGFloat followingStartX = previousCenterX +
                previousItem.labelWidth * 0.5 +
                NBBarrageFollowingSpacing +
                labelWidth * 0.5;
            localStart.x = MAX(localStart.x, followingStartX);
        }
    } else {
        fixedStart = [screenCoordinateSpace convertPoint:screenStart
                                        toCoordinateSpace:fixedCoordinateSpace];
        fixedEnd = [screenCoordinateSpace convertPoint:screenEnd
                                      toCoordinateSpace:fixedCoordinateSpace];
        CGPoint fixedAxisOrigin = [screenCoordinateSpace convertPoint:CGPointZero
                                                     toCoordinateSpace:fixedCoordinateSpace];
        CGPoint fixedAxisX = [screenCoordinateSpace convertPoint:CGPointMake(1.0, 0.0)
                                                toCoordinateSpace:fixedCoordinateSpace];

        CGFloat localScaleX = CGRectGetWidth(window.bounds) / CGRectGetWidth(fixedBounds);
        CGFloat localScaleY = CGRectGetHeight(window.bounds) / CGRectGetHeight(fixedBounds);
        CGPoint (^mapFixedPointToWindowBounds)(CGPoint) = ^CGPoint(CGPoint point) {
            return CGPointMake(CGRectGetMinX(window.bounds) +
                                   (point.x - CGRectGetMinX(fixedBounds)) * localScaleX,
                               CGRectGetMinY(window.bounds) +
                                   (point.y - CGRectGetMinY(fixedBounds)) * localScaleY);
        };
        localStart = mapFixedPointToWindowBounds(fixedStart);
        localEnd = mapFixedPointToWindowBounds(fixedEnd);
        CGPoint localAxisOrigin = mapFixedPointToWindowBounds(fixedAxisOrigin);
        CGPoint localAxisX = mapFixedPointToWindowBounds(fixedAxisX);
        textAngle = atan2(localAxisX.y - localAxisOrigin.y,
                          localAxisX.x - localAxisOrigin.x);
    }

    label.bounds = CGRectMake(0.0, 0.0, labelWidth, labelHeight);
    label.center = localStart;
    label.transform = CGAffineTransformMakeRotation(textAngle);

    [rootView addSubview:label];
    NBActiveBarrageItem *activeItem = [[NBActiveBarrageItem alloc] init];
    activeItem.label = label;
    activeItem.startX = localStart.x;
    activeItem.endX = localEnd.x;
    activeItem.labelWidth = labelWidth;
    activeItem.startTime = CACurrentMediaTime();
    [self.activeBarrageItems addObject:activeItem];

    CGFloat travelDistance = fabs(localStart.x - localEnd.x);
    NSTimeInterval duration = directLandscapeCanvas
        ? MAX(0.1, travelDistance / NBBarragePointsPerSecond)
        : MAX(6.0, MIN(11.0, travelDistance / NBBarragePointsPerSecond));
    NSLog(@"[NotificationBridge] barrage event=animation-start id=%@ hostClass=%@ orientationAware=%@ foregroundView=%@ directLandscapeCanvas=%@ active=%lu windowFrame=%@ windowBounds=%@ rootViewBounds=%@ screen=%@ fixedBounds=%@ screenStart=%@ screenEnd=%@ fixedStart=%@ fixedEnd=%@ localStart=%@ localEnd=%@ textAngle=%.3f labelBounds=%@ duration=%.2f",
          event.eventIdentifier,
          NSStringFromClass(window.class),
          self.usesOrientationAwareSystemWindow ? @"yes" : @"no",
          self.usesForegroundApplicationView ? @"yes" : @"no",
          directLandscapeCanvas ? @"yes" : @"no",
          (unsigned long)self.activeBarrageItems.count,
          NSStringFromCGRect(window.frame),
          NSStringFromCGRect(window.bounds),
          NSStringFromCGRect(rootView.bounds),
          NSStringFromCGRect(screenBounds),
          NSStringFromCGRect(fixedBounds),
          NSStringFromCGPoint(screenStart),
          NSStringFromCGPoint(screenEnd),
          NSStringFromCGPoint(fixedStart),
          NSStringFromCGPoint(fixedEnd),
          NSStringFromCGPoint(localStart),
          NSStringFromCGPoint(localEnd),
          textAngle,
          NSStringFromCGRect(label.bounds),
          duration);
    if (NBIsSpringBoardProcess()) {
        NBRecordWindowDiagnostic(@{
            @"phase": @"animation-start",
            @"windowClass": NSStringFromClass(window.class),
            @"orientationAware": @(self.usesOrientationAwareSystemWindow),
            @"directLandscapeCanvas": @(directLandscapeCanvas),
            @"windowSceneClass": window.windowScene == nil ? @"" : NSStringFromClass(window.windowScene.class),
            @"windowFrame": NSStringFromCGRect(window.frame),
            @"windowBounds": NSStringFromCGRect(window.bounds),
            @"rootViewBounds": NSStringFromCGRect(rootView.bounds),
            @"screenBounds": NSStringFromCGRect(screenBounds),
            @"localStart": NSStringFromCGPoint(localStart),
            @"localEnd": NSStringFromCGPoint(localEnd),
            @"textAngle": @(textAngle)
        });
    }
    if (self.usesForegroundApplicationView) {
        [NBBridgeTransport sendClientDiagnosticDictionary:@{
            @"phase": @"animation-start",
            @"bundleIdentifier": NSBundle.mainBundle.bundleIdentifier ?: @"",
            @"processName": NSProcessInfo.processInfo.processName,
            @"hostWindowClass": NSStringFromClass(window.class),
            @"windowSceneClass": window.windowScene == nil ? @"" : NSStringFromClass(window.windowScene.class),
            @"hostWindowFrame": NSStringFromCGRect(window.frame),
            @"hostWindowBounds": NSStringFromCGRect(window.bounds),
            @"overlayViewClass": NSStringFromClass(rootView.class),
            @"overlayViewFrame": NSStringFromCGRect(rootView.frame),
            @"overlayViewBounds": NSStringFromCGRect(rootView.bounds),
            @"screenBounds": NSStringFromCGRect(screenBounds),
            @"directLandscapeCanvas": @(directLandscapeCanvas),
            @"localStart": NSStringFromCGPoint(localStart),
            @"localEnd": NSStringFromCGPoint(localEnd),
            @"textAngle": @(textAngle)
        }];
    }
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:UIViewAnimationOptionCurveLinear |
                                UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         label.center = localEnd;
                     }
                     completion:^(__unused BOOL finished) {
                         [label removeFromSuperview];
                         [self.activeBarrageItems removeObject:activeItem];
                         NSLog(@"[NotificationBridge] barrage event=animation-complete id=%@ finished=%@ remaining=%lu",
                               event.eventIdentifier,
                               finished ? @"yes" : @"no",
                               (unsigned long)self.activeBarrageItems.count);
                         if (self.activeBarrageItems.count == 0 &&
                             self.queuedEvents.count == 0 &&
                             self.usesForegroundApplicationView) {
                             [self.foregroundOverlayView removeFromSuperview];
                             self.foregroundOverlayView = nil;
                             self.foregroundHostWindow = nil;
                             self.usesForegroundApplicationView = NO;
                         }
                         [self displayNextEventIfPossible];
                     }];
    [self displayNextEventIfPossible];
}

@end
