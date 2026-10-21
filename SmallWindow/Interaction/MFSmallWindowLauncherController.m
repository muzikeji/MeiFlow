#import "MFSmallWindowPresentationMetrics.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowAccessoryLayout.h"
#import "MFLauncherPandaInteraction.h"
#import "../../Runtime/MFConstants.h"
#import "../../Runtime/MFLauncherOrbImageStore.h"
#import "../../Runtime/MFExternalApplicationDiagnostics.h"

#import <QuartzCore/QuartzCore.h>
#import <roothide.h>
#include <float.h>
#include <math.h>
#include <string.h>

#import "Runtime/MFSceneStateBridge.h"
#import "MFPassThroughWindow.h"
#import "MFFullscreenShrinkGestureRecognizer.h"
#import "MFSmallWindowAppCatalog.h"
#import "MFSmallWindowFunctionAppearance.h"
#import "MFSmallWindowDisplayCoordinateMapper.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInteractionGeometry.h"
#import "MFSmallWindowLandscapeWorkspaceGeometry.h"
#import "MFSmallWindowMorePanelController.h"
#import "MFSmallWindowQuickItem.h"
#import "MFSmallWindowQuickItemProvider.h"
#import "MFSystemCornerPanGestureRecognizer.h"
#import "MFSystemLockState.h"
#import "MFLauncherVisibilityLog.h"
#include <notify.h>
#import "MFSystemMorePanelDismissGestureRecognizer.h"

static CGFloat const MFLauncherAppIconSize = 40.0;
static CGFloat const MFLauncherFanHitExpansion = 12.0;
static CGFloat const MFLauncherPandaOrbSize = 58.0;
static CGFloat const MFLauncherPandaHiddenAlpha = 0.50;
static NSString * const MFLauncherMoreItemIdentifier = @"__meiflow_more__";

// Observes touch-down without claiming or delaying the underlying App's touch.
@interface MFLauncherOutsideTouchObserver : UIGestureRecognizer <UIGestureRecognizerDelegate>
@property (nonatomic, copy) void (^touchDownHandler)(UITouch *touch);
@end
@implementation MFLauncherOutsideTouchObserver
- (instancetype)init {
    self=[super initWithTarget:nil action:NULL];
    if (self) { self.delegate=self; self.cancelsTouchesInView=NO; self.delaysTouchesBegan=NO; self.delaysTouchesEnded=NO; }
    return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (recognizer==self && self.touchDownHandler) self.touchDownHandler(touch);
    return NO;
}
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { (void)other; return NO; }
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other { (void)other; return YES; }
@end

typedef NS_ENUM(NSUInteger, MFLauncherPandaTouchRegion) {
    MFLauncherPandaTouchUnknown = 0,
    MFLauncherPandaTouchInside,
    MFLauncherPandaTouchOutside
};

static MFLauncherPandaTouchRegion MFLauncherClassifyPandaTouch(
    UITouch *touch, UIWindow *window, NSArray<UIView *> *controls,
    CGPoint *windowPointOut
) {
    if (windowPointOut) *windowPointOut=CGPointZero;
    if (!touch || !window) return MFLauncherPandaTouchUnknown;
    for (UIView *view in controls) {
        if (!view.hidden && view.window==window &&
            [touch.view isDescendantOfView:view]) return MFLauncherPandaTouchInside;
    }
    UIWindow *touchWindow=touch.window ?: touch.view.window;
    if (!touchWindow) return MFLauncherPandaTouchUnknown;
    CGPoint point=[touch locationInView:touchWindow];
    @try {
        // UIView's layer conversion is not the cross-window display contract.
        // Use UICoordinateSpace between windows, then one common layer tree.
        if (touchWindow!=window) point=[window convertPoint:point fromCoordinateSpace:touchWindow];
    } @catch (__unused NSException *exception) { return MFLauncherPandaTouchUnknown; }
    if (!isfinite(point.x)||!isfinite(point.y)) return MFLauncherPandaTouchUnknown;
    if (windowPointOut) *windowPointOut=point;
    NSUInteger checked=0;
    for (UIView *view in controls) {
        if (view.hidden) continue;
        if (view.window!=window) return MFLauncherPandaTouchUnknown;
        CALayer *source=view.layer,*destination=window.layer;
        if (source.presentationLayer && destination.presentationLayer) {
            source=source.presentationLayer;destination=destination.presentationLayer;
        }
        CGRect rect=[source convertRect:source.bounds toLayer:destination];
        if (CGRectIsEmpty(rect)||CGRectIsNull(rect)||CGRectIsInfinite(rect)) return MFLauncherPandaTouchUnknown;
        checked++;
        if (CGRectContainsPoint(rect,point)) return MFLauncherPandaTouchInside;
    }
    return checked>0 ? MFLauncherPandaTouchOutside : MFLauncherPandaTouchUnknown;
}

static UIImage *MFLauncherPandaImage(void) {
    NSString *installedPath = jbroot(
        @"/Library/Application Support/MeiFlow/MeiFlowPandaOrb.png"
    );
    for (NSString *path in @[
            installedPath ?: @"",
            @"/Library/Application Support/MeiFlow/MeiFlowPandaOrb.png",
            @"/var/jb/Library/Application Support/MeiFlow/MeiFlowPandaOrb.png"
        ]) {
        if (path.length == 0) {
            continue;
        }
        UIImage *image = [UIImage imageWithContentsOfFile:path];
        if (image != nil) {
            return image;
        }
    }
    return nil;
}

// The image Settings stored for the orb (jpg / png become a PNG, gif stays
// animated), or nil for the bundled panda.
static UIImage *MFLauncherCustomOrbImage(void) {
    BOOL animated = NO;
    NSString *path = MFLauncherOrbImageCurrentPath(MFLauncherOrbImageDefaultDirectory(), &animated);
    NSData *data = path == nil ? nil : [NSData dataWithContentsOfFile:path];
    if (data.length == 0) return nil;
    CGFloat scale = UIScreen.mainScreen.scale > 0.0 ? UIScreen.mainScreen.scale : 3.0;
    if (animated) {
        NSTimeInterval duration = 0.0;
        NSArray *frames = MFLauncherOrbImageAnimationFrames(data, &duration);
        if (frames.count >= 2) {
            NSMutableArray<UIImage *> *images = [NSMutableArray arrayWithCapacity:frames.count];
            for (id frame in frames) {
                [images addObject:[UIImage imageWithCGImage:(__bridge CGImageRef)frame
                                                      scale:scale
                                                orientation:UIImageOrientationUp]];
            }
            return [UIImage animatedImageWithImages:images
                                           duration:duration > 0.0 ? duration : 0.1 * images.count];
        }
    }
    return [UIImage imageWithData:data scale:scale];
}

// Custom image filling the round orb, else the panda as before, else the emoji.
static BOOL MFLauncherApplyOrbImage(UIButton *orb) {
    UIImage *custom = MFLauncherCustomOrbImage();
    UIImage *image = custom ?: MFLauncherPandaImage();
    [orb setTitle:nil forState:UIControlStateNormal];
    orb.backgroundColor = nil;
    if (image != nil) {
        [orb setImage:image forState:UIControlStateNormal];
        orb.contentHorizontalAlignment = custom != nil ?
            UIControlContentHorizontalAlignmentFill : UIControlContentHorizontalAlignmentCenter;
        orb.contentVerticalAlignment = custom != nil ?
            UIControlContentVerticalAlignmentFill : UIControlContentVerticalAlignmentCenter;
        orb.imageView.contentMode = custom != nil ?
            UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit;
        orb.imageView.layer.cornerRadius = custom != nil ? MFLauncherPandaOrbSize * 0.5 : 0.0;
        orb.imageView.clipsToBounds = custom != nil;
    } else {
        [orb setImage:nil forState:UIControlStateNormal];
        [orb setTitle:@"🐼" forState:UIControlStateNormal];
        orb.titleLabel.font = [UIFont systemFontOfSize:36.0];
        orb.backgroundColor = [UIColor colorWithRed:1.0
                                              green:0.91
                                               blue:0.55
                                              alpha:0.98];
    }
    return custom != nil;
}

static CGFloat MFLauncherClamp(CGFloat value,
                               CGFloat minimum,
                               CGFloat maximum) {
    return MIN(MAX(value, minimum), maximum);
}

static BOOL MFLauncherVisibleFloatingDockWindowLevel(CGFloat *levelOut) {
    if (![NSThread isMainThread]) {
        return NO;
    }
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        return NO;
    }
    Class dockWindowClass = NSClassFromString(@"SBFloatingDockWindow");
    BOOL found = NO;
    CGFloat highestLevel = -CGFLOAT_MAX;
    for (UIWindow *window in scene.windows ?: @[]) {
        NSString *className = NSStringFromClass(window.class) ?: @"";
        BOOL recognized = [className isEqualToString:
            @"SBFloatingDockWindow"];
        if (!recognized && dockWindowClass != Nil) {
            recognized = [window isKindOfClass:dockWindowClass];
        }
        if (!recognized || window.hidden || window.alpha <= 0.01 ||
            !isfinite(window.windowLevel)) {
            continue;
        }
        highestLevel = MAX(highestLevel, window.windowLevel);
        found = YES;
    }
    if (found && levelOut != NULL) {
        *levelOut = highestLevel;
    }
    return found;
}

static BOOL MFLauncherForegroundIsLandscape(
    BOOL *resolvedOut,
    UIInterfaceOrientation *interfaceOrientationOut,
    NSString **routeOut,
    NSDictionary<NSString *, id> **evidenceOut
) {
    if (resolvedOut != NULL) {
        *resolvedOut = NO;
    }
    if (interfaceOrientationOut != NULL) {
        *interfaceOrientationOut = UIInterfaceOrientationUnknown;
    }
    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier, &frontmostDetails);
    MFSmallWindowLauncherFrontmostState launcherFrontmostState =
        MFSmallWindowLauncherFrontmostStateUnresolved;
    if (frontmostState == MFFrontmostApplicationResolutionStateHome) {
        launcherFrontmostState = MFSmallWindowLauncherFrontmostStateHome;
    } else if (frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        frontmostBundleIdentifier.length > 0) {
        launcherFrontmostState =
            MFSmallWindowLauncherFrontmostStateApplication;
    }

    NSDictionary<NSString *, id> *systemOrientationDetails = nil;
    NSInteger exactSystemOrientation = UIInterfaceOrientationUnknown;
    BOOL exactSystemOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &exactSystemOrientation, &systemOrientationDetails);
    MFMainDisplayOrientationResolutionState systemOrientation =
        (MFMainDisplayOrientationResolutionState)[
            systemOrientationDetails[@"stateValue"] integerValue];
    MFSmallWindowLauncherOrientationEvidence systemEvidence =
        MFSmallWindowLauncherOrientationEvidenceUnresolved;
    BOOL systemOrientationConflict =
        [systemOrientationDetails[@"conflictingSamples"] boolValue];
    BOOL systemDirectionalConflict =
        [systemOrientationDetails[@"directionalConflict"] boolValue];
    if (systemOrientationConflict) {
        systemEvidence = MFSmallWindowLauncherOrientationEvidenceConflict;
    } else if (systemOrientation ==
            MFMainDisplayOrientationResolutionStatePortrait) {
        systemEvidence = MFSmallWindowLauncherOrientationEvidencePortrait;
    } else if (systemOrientation ==
            MFMainDisplayOrientationResolutionStateLandscape) {
        systemEvidence = MFSmallWindowLauncherOrientationEvidenceLandscape;
    }

    NSDictionary<NSString *, id> *sample =
        [MFSceneStateBridge latestForegroundState];
    NSString *sampleBundleIdentifier =
        [sample[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? sample[@"bundleIdentifier"] : @"";
    NSNumber *active = [sample[@"active"] isKindOfClass:NSNumber.class]
        ? sample[@"active"] : nil;
    NSNumber *landscape =
        [sample[@"landscape"] isKindOfClass:NSNumber.class]
            ? sample[@"landscape"] : nil;
    NSNumber *width = [sample[@"width"] isKindOfClass:NSNumber.class]
        ? sample[@"width"] : nil;
    NSNumber *height = [sample[@"height"] isKindOfClass:NSNumber.class]
        ? sample[@"height"] : nil;
    NSDate *capturedAt = [sample[@"capturedAt"] isKindOfClass:NSDate.class]
        ? sample[@"capturedAt"] : nil;
    NSDate *receivedAt = [sample[@"receivedAt"] isKindOfClass:NSDate.class]
        ? sample[@"receivedAt"] : nil;
    NSDate *now = [NSDate date];
    NSTimeInterval captureAge = capturedAt == nil
        ? DBL_MAX : [now timeIntervalSinceDate:capturedAt];
    NSTimeInterval receiveAge = receivedAt == nil
        ? DBL_MAX : [now timeIntervalSinceDate:receivedAt];
    BOOL fresh = captureAge >= -0.5 && captureAge <= 2.0 &&
        receiveAge >= -0.5 && receiveAge <= 2.0;
    BOOL boundsValid = width.doubleValue > 0.0 && height.doubleValue > 0.0;
    BOOL boundsAgree = landscape != nil && boundsValid &&
        landscape.boolValue == (width.doubleValue > height.doubleValue);
    BOOL bridgeBundleMatches = launcherFrontmostState ==
            MFSmallWindowLauncherFrontmostStateApplication &&
        [sampleBundleIdentifier isEqualToString:frontmostBundleIdentifier];
    BOOL bridgeResolved = active.boolValue && landscape != nil &&
        boundsAgree && bridgeBundleMatches;
    MFSmallWindowLauncherOrientationDecision decision =
        MFSmallWindowLauncherOrientationDecisionForEvidence(
            systemEvidence,
            launcherFrontmostState,
            bridgeResolved,
            landscape.boolValue
        );
    NSString *route = @"frontmost-unresolved-fail-closed";
    if (launcherFrontmostState ==
            MFSmallWindowLauncherFrontmostStateHome) {
        route = @"frontmost-home-portrait";
    } else if (systemOrientationConflict) {
        route =
            @"springboard-main-display-orientation-conflict-fail-closed";
    } else if (systemEvidence !=
            MFSmallWindowLauncherOrientationEvidenceUnresolved) {
        route = @"springboard-main-display-interface-orientation";
    } else if (launcherFrontmostState ==
            MFSmallWindowLauncherFrontmostStateApplication &&
        bridgeResolved) {
        route = @"foreground-active-window-scene-bridge";
    } else if (launcherFrontmostState ==
            MFSmallWindowLauncherFrontmostStateApplication) {
        route = @"foreground-bridge-invalid-fail-closed";
    }
    if (routeOut != NULL) {
        *routeOut = route;
    }
    if (resolvedOut != NULL) {
        *resolvedOut = decision.resolved;
    }
    UIInterfaceOrientation exactOrientation = UIInterfaceOrientationUnknown;
    if (launcherFrontmostState ==
            MFSmallWindowLauncherFrontmostStateHome) {
        exactOrientation = UIInterfaceOrientationPortrait;
    } else if (!systemOrientationConflict &&
        !systemDirectionalConflict && exactSystemOrientationResolved) {
        exactOrientation =
            (UIInterfaceOrientation)exactSystemOrientation;
    }
    if (interfaceOrientationOut != NULL) {
        *interfaceOrientationOut = exactOrientation;
    }
    if (evidenceOut != NULL) {
        *evidenceOut = @{
            @"capturedAt": [NSDate date],
            @"decisionResolved": @(decision.resolved),
            @"decisionLandscape": @(decision.landscape),
            @"exactOrientationResolved": @(
                exactOrientation != UIInterfaceOrientationUnknown),
            @"exactInterfaceOrientation": @(exactOrientation),
            @"route": route,
            @"frontmostState":
                MFFrontmostApplicationResolutionStateName(frontmostState),
            @"frontmostStateValue": @(frontmostState),
            @"frontmostBundleIdentifier":
                frontmostBundleIdentifier ?: @"",
            @"frontmostDetails": frontmostDetails ?: @{},
            @"systemOrientationState":
                MFMainDisplayOrientationResolutionStateName(
                    systemOrientation),
            @"systemOrientationStateValue": @(systemOrientation),
            @"systemOrientationDetails": systemOrientationDetails ?: @{},
            @"bridge": @{
                @"bundleIdentifier": sampleBundleIdentifier ?: @"",
                @"active": @(active.boolValue),
                @"landscape": @(landscape.boolValue),
                @"width": @(width.doubleValue),
                @"height": @(height.doubleValue),
                @"captureAge": @(captureAge == DBL_MAX ? -1.0 : captureAge),
                @"receiveAge": @(receiveAge == DBL_MAX ? -1.0 : receiveAge),
                @"fresh": @(fresh),
                @"boundsValid": @(boundsValid),
                @"boundsAgree": @(boundsAgree),
                @"bundleMatches": @(bridgeBundleMatches),
                @"resolved": @(bridgeResolved)
            },
            @"homePortraitOverridesStaleOrientation": @(
                launcherFrontmostState ==
                    MFSmallWindowLauncherFrontmostStateHome),
            @"unresolvedEvidenceFallsClosed": @YES,
            @"readOnly": @YES
        };
    }
    return decision.landscape;
}

static BOOL MFLauncherPandaDisplayGeometry(
    UIView *rootView,
    UIWindow *window,
    UIInterfaceOrientation orientation,
    CGRect *displayBoundsOut,
    CGRect *safeDisplayBoundsOut,
    NSDictionary<NSString *, id> **detailsOut
) {
    if (displayBoundsOut != NULL) {
        *displayBoundsOut = CGRectZero;
    }
    if (safeDisplayBoundsOut != NULL) {
        *safeDisplayBoundsOut = CGRectZero;
    }
    UIWindowScene *windowScene = window.windowScene;
    UIScreen *screen = windowScene.screen ?: UIScreen.mainScreen;
    id<UICoordinateSpace> displaySpace = screen.coordinateSpace;
    CGRect displayBounds = displaySpace.bounds;
    CGRect localSafeBounds = rootView.safeAreaLayoutGuide.layoutFrame;
    if (CGRectIsEmpty(localSafeBounds)) {
        localSafeBounds = rootView.bounds;
    }
    CGRect convertedSafeBounds = CGRectStandardize(
        [rootView convertRect:localSafeBounds
             toCoordinateSpace:displaySpace]);
    CGRect safeDisplayBounds = CGRectIntersection(
        CGRectStandardize(displayBounds), convertedSafeBounds);
    CGPoint displayCenter = CGPointMake(
        CGRectGetMidX(displayBounds), CGRectGetMidY(displayBounds));
    CGPoint localCenter = [rootView convertPoint:displayCenter
                             fromCoordinateSpace:displaySpace];
    CGPoint roundTripCenter = [rootView convertPoint:localCenter
                                   toCoordinateSpace:displaySpace];
    CGFloat roundTripDelta = hypot(
        roundTripCenter.x - displayCenter.x,
        roundTripCenter.y - displayCenter.y);
    BOOL concreteLandscape = UIInterfaceOrientationIsLandscape(orientation);
    BOOL displayLandscape = CGRectGetWidth(displayBounds) >
        CGRectGetHeight(displayBounds);
    BOOL valid = rootView != nil && window != nil &&
        rootView.window == window && concreteLandscape &&
        !CGRectIsEmpty(displayBounds) && displayLandscape &&
        !CGRectIsEmpty(safeDisplayBounds) && isfinite(roundTripDelta) &&
        roundTripDelta <= 1.0;
    if (valid && displayBoundsOut != NULL) {
        *displayBoundsOut = displayBounds;
    }
    if (valid && safeDisplayBoundsOut != NULL) {
        *safeDisplayBoundsOut = safeDisplayBounds;
    }
    if (detailsOut != NULL) {
        *detailsOut = @{
            @"resolved": @(valid),
            @"interfaceOrientation": @(orientation),
            @"orientationLandscape": @(concreteLandscape),
            @"displayBounds": NSStringFromCGRect(displayBounds),
            @"displayLandscape": @(displayLandscape),
            @"localSafeBounds": NSStringFromCGRect(localSafeBounds),
            @"safeDisplayBounds": NSStringFromCGRect(safeDisplayBounds),
            @"roundTripDelta": @(isfinite(roundTripDelta) ?
                roundTripDelta : -1.0),
            @"coordinateSpace": @"UIScreen.coordinateSpace",
            @"conversion": @"UIView-UICoordinateSpace-round-trip",
            @"readOnly": @YES
        };
    }
    return valid;
}

@interface MFSmallWindowLauncherController ()

@property (nonatomic, strong, nullable) MFPassThroughWindow *window;
@property (nonatomic, strong, nullable) UIView *rootView;
@property (nonatomic, strong, nullable) UIButton *pandaOrbButton;
@property (nonatomic, assign) CGPoint pandaOrbDragStartCenter;
@property (nonatomic, assign) BOOL pandaPanStartedExpanded;
@property (nonatomic, assign) NSUInteger pandaSelectionGeneration;
@property (nonatomic, strong) MFLauncherOutsideTouchObserver *pandaOutsideObserver;
@property (nonatomic, assign) BOOL pandaOutsideObserverRegistered;
@property (nonatomic, copy) NSString *moreDismissIdentity;
@property (nonatomic, assign) NSUInteger moreDismissGeneration;
@property (nonatomic, assign) BOOL pandaOrbRevealed;
@property (nonatomic, assign) BOOL pandaOrbOnLeftSide;
@property (nonatomic, assign) BOOL landscapeMode;
@property (nonatomic, assign) BOOL orientationRouteResolved;
@property (nonatomic, assign) UIInterfaceOrientation
    resolvedDisplayOrientation;
@property (nonatomic, assign) BOOL pandaGeometryResolved;
@property (nonatomic, assign) CGRect pandaDisplayBounds;
@property (nonatomic, assign) CGRect pandaSafeDisplayBounds;
@property (nonatomic, assign) CGRect lastSceneBounds;
@property (nonatomic, copy, nullable) NSString *lastDisplayTransform;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *pandaGeometryDetails;
@property (nonatomic, strong, nullable) UIView *landscapeRailView;
@property (nonatomic, strong, nullable) UIScrollView *landscapeRailScrollView;
@property (nonatomic, copy) NSArray<UIButton *> *landscapeRailButtons;
@property (nonatomic, copy) NSArray<NSString *> *landscapeRailItemIdentifiers;
@property (nonatomic, assign) BOOL landscapeRailRequestedVisible;
@property (nonatomic, assign) BOOL landscapeRailVisible;
@property (nonatomic, copy) NSString *landscapeRailHitContractSignature;
@property (nonatomic, assign) BOOL landscapeQuickSessionDockVisible;
@property (nonatomic, copy) NSString *orientationResolutionRoute;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *orientationEvidenceDetails;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *systemOverlayOcclusionDetails;
@property (nonatomic, copy) NSString *lastOrientationRefreshReason;
@property (nonatomic, assign) NSUInteger orientationRefreshGeneration;
@property (nonatomic, assign) BOOL hiddenForActiveWindow;
@property (nonatomic, assign) BOOL inputSuppressedForTransition;

@property (nonatomic, copy) NSArray<UIButton *> *fanButtons;
@property (nonatomic, copy) NSArray<NSValue *> *fanHitFrames;
@property (nonatomic, weak, nullable) UIButton *selectedFanButton;
@property (nonatomic, assign) BOOL fanMenuVisible;
@property (nonatomic, assign) MFSmallWindowLauncherFanDismissalState
    fanDismissalState;

@property (nonatomic, strong, nullable)
    MFSmallWindowMorePanelController *morePanelController;
@property (nonatomic, assign) MFSmallWindowRequestSource appPanelLaunchSource;
@property (nonatomic, assign) MFSmallWindowLauncherMiniAnchorSide
    appPanelAnchorSide;
@property (nonatomic, assign) BOOL appPanelAnchorSideValid;
@property (nonatomic, assign) BOOL systemSwitcherVisuallyOccluded;
@property (nonatomic, assign) BOOL rotationTransitionInFlight;
@property (nonatomic, assign) BOOL lastShowPandaDecisionValid;
@property (nonatomic, assign) BOOL lastShowPandaDecision;
@property (nonatomic, copy) NSString *lastPreferencesReloadReason;
@property (nonatomic, assign) int lockStateNotifyToken;
@property (nonatomic, assign) NSUInteger orientationResampleAttempt;
@property (nonatomic, assign) NSUInteger rotationTransitionGeneration;
@property (nonatomic, assign) CGFloat launcherWindowAlphaBeforeSwitcher;

@property (nonatomic, assign) BOOL windowElevatedForInteraction;
@property (nonatomic, copy) NSString *windowLevelRoute;

@property (nonatomic, strong, nullable)
    MFSystemCornerPanGestureRecognizer *globalCornerPan;
@property (nonatomic, assign) BOOL systemGlobalGestureRouterInstalled;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *systemGlobalGestureRegistrationDetails;
@property (nonatomic, assign) NSUInteger globalGestureInstallGeneration;
@property (nonatomic, strong, nullable)
    MFFullscreenShrinkGestureRecognizer *fullscreenShrinkPan;
@property (nonatomic, assign) BOOL fullscreenShrinkGestureRouterInstalled;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *fullscreenShrinkGestureRegistrationDetails;
@property (nonatomic, assign) NSUInteger fullscreenShrinkInstallGeneration;

- (void)rebuildLandscapeRailButtons;
- (void)layoutLandscapeRail;
- (void)emitLandscapeRailHitContractForReason:(NSString *)reason;
- (void)layoutMorePanelForCurrentOrientation;
- (void)setLandscapeRailRequestedVisible:(BOOL)visible
                                animated:(BOOL)animated
                                  reason:(NSString *)reason;
- (void)reconcileVisualWindowVisibilityForReason:(NSString *)reason;
- (void)handleRotationTransitionBegan:(BOOL)began size:(CGSize)size;
- (void)reloadPreferencesForReason:(NSString *)reason;
- (void)scheduleOrientationResampleAfterGeneration:(NSUInteger)generation;

@end

// Settings saved or cleared the custom orb image; swap it in place.
static void MFLauncherOrbImageChanged(__unused CFNotificationCenterRef center, void *observer,
                                      __unused CFNotificationName name, __unused const void *object,
                                      __unused CFDictionaryRef userInfo) {
    __weak MFSmallWindowLauncherController *controller =
        (__bridge MFSmallWindowLauncherController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIButton *orb = controller.pandaOrbButton;
        if (orb == nil) return;
        BOOL custom = MFLauncherApplyOrbImage(orb);
        NSLog(@"[MeiFlow] launcher event=orb-image-applied custom=%d reason=settings-changed", custom);
    });
}

// 453 (B32): the launcher window lives in SpringBoard's main window scene
// and is rotated by UIKit with it. Its root controller reports each
// interface rotation so the launcher hides the window for the duration of
// the transition (the user sees black canvases only while the orb window is
// on screen) and so the capture gets a rotation event from SpringBoard's own
// process. 457: the hide is the working mitigation. 455 turned it off on the
// assumption that the window's opaque flag painted the black canvas; the
// device showed the black canvas (and the orb swinging across the screen
// through UIKit's 180° animation) back the same day, so the switch is on.
// 458: the root controller is portrait-only, so UIKit no longer rotates the
// window and this transition should never begin; the hide stays as the
// fallback if it does (coordinator completion, 1.5 s safety timer).
static BOOL const MFLauncherHidesWindowDuringRotation = YES;

@interface MFLauncherRootViewController : UIViewController
@property (nonatomic, copy, nullable) void (^rotationTransitionHandler)(BOOL began, CGSize size);
@end
@implementation MFLauncherRootViewController
- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    void (^handler)(BOOL, CGSize) = self.rotationTransitionHandler;
    if (handler == nil) return;
    handler(YES, size);
    [coordinator animateAlongsideTransition:nil
        completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            handler(NO, size);
        }];
}
// 458 (B33): the launcher window never rotates with UIKit. A 180° flip of a
// landscape App made UIKit rotate this window in two 90° parts through the
// portrait size (device 2026-10-20 17:13, transition sizes 393×852 →
// 852×393 → 852×393 → 393×852); that animation was the black canvas, and
// hiding the window for it (453/457) was the orb vanishing on every flip.
// The window stays in the screen's fixed (portrait) coordinate space; the
// landscape placement of the orb, the App rail and the "more" panel already
// goes through display-space conversions and the resolved view-to-display
// transform, so the orb is repositioned by the launcher's own orientation
// route without any window animation.
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
- (BOOL)shouldAutorotate {
    return NO;
}
@end

@implementation MFSmallWindowLauncherController

- (MFSmallWindowLauncherWindowLevelState)launcherWindowLevelState {
    MFSmallWindowLauncherWindowLevelState state =
        MFSmallWindowLauncherWindowLevelStateNone;
    if (self.fanMenuVisible && !self.landscapeMode) {
        state |= MFSmallWindowLauncherWindowLevelStatePortraitFan;
    }
    if (self.morePanelController.isVisible) {
        state |= MFSmallWindowLauncherWindowLevelStateAppPanel;
    }
    if (self.landscapeMode && self.pandaOrbButton != nil &&
        !self.pandaOrbButton.hidden) {
        state |= MFSmallWindowLauncherWindowLevelStateLandscapePanda;
    }
    if (self.hiddenForActiveWindow || self.systemSwitcherVisuallyOccluded ||
        !self.orientationRouteResolved || [self isSpringBoardLocked]) {
        state |=
            MFSmallWindowLauncherWindowLevelStateInteractionBlocked;
    }
    return state;
}

- (void)reconcileLauncherWindowLevelForReason:(NSString *)reason {
    if (self.window == nil) {
        return;
    }
    MFSmallWindowLauncherWindowLevelState state =
        [self launcherWindowLevelState];
    CGFloat stableBase =
        MFSmallWindowStablePresentationBaseWindowLevel();
    CGFloat visibleDockLevel = 0.0;
    BOOL visibleDockLevelAvailable =
        MFLauncherVisibleFloatingDockWindowLevel(&visibleDockLevel);
    CGFloat targetLevel = (CGFloat)
        MFSmallWindowLauncherWindowLevelForState(
            state,
            stableBase,
            visibleDockLevelAvailable,
            visibleDockLevel
        );
    double offset = targetLevel - stableBase;
    BOOL fanAboveDock =
        (state & MFSmallWindowLauncherWindowLevelStatePortraitFan) != 0 &&
        (state & MFSmallWindowLauncherWindowLevelStateInteractionBlocked) == 0;
    BOOL elevated = targetLevel > stableBase;
    NSString *route = fanAboveDock
        ? @"portrait-fan-above-floating-dock"
        : (elevated
            ? @"temporary-interaction-above-meiflow-shells"
            : @"baseline-below-meiflow-shells-passthrough");
    BOOL changed = self.window.windowLevel != targetLevel ||
        self.windowElevatedForInteraction != elevated ||
        ![self.windowLevelRoute isEqualToString:route];
    self.window.windowLevel = targetLevel;
    self.windowElevatedForInteraction = elevated;
    self.windowLevelRoute = route;
    if (!changed) {
        return;
    }
    [self emitInteractionEvent:@"launcher-window-level-reconciled"
                       details:@{
        @"reason": reason ?: @"",
        @"state": @(state),
        @"windowLevel": @(targetLevel),
        @"stablePresentationBaseWindowLevel": @(stableBase),
        @"windowLevelOffsetFromStableBase": @(offset),
        @"visibleFloatingDockLevelAvailable": @(
            visibleDockLevelAvailable),
        @"visibleFloatingDockWindowLevel": visibleDockLevelAvailable
            ? @(visibleDockLevel) : @(-1.0),
        @"elevatedForInteraction": @(elevated),
        @"route": route,
        @"madeKeyWindow": @NO
    }];
}

- (void)reconcileVisualWindowVisibilityForReason:(NSString *)reason {
    if (self.window == nil) {
        return;
    }
    MFSmallWindowLauncherVisualWindowState state = {
        .fanVisible = self.fanMenuVisible,
        .fanDismissalInFlight =
            MFSmallWindowLauncherFanDismissalIsInFlight(
                self.fanDismissalState),
        .morePanelVisible = self.morePanelController.isVisible,
        .pandaVisible = self.pandaOrbButton != nil &&
            !self.pandaOrbButton.hidden,
        .landscapeRailVisible = self.landscapeRailVisible,
        .systemOccluded = self.systemSwitcherVisuallyOccluded,
        .locked = [self isSpringBoardLocked],
        .hiddenForActiveWindow = self.hiddenForActiveWindow
    };
    // 453/457: the window is off screen while UIKit rotates it; a visible
    // rotation paints a black canvas and swings the orb across the display
    // (455 kept it visible with the window non-opaque, which changed nothing).
    BOOL visible = MFSmallWindowLauncherVisualWindowShouldBeVisible(state) &&
        !(MFLauncherHidesWindowDuringRotation && self.rotationTransitionInFlight);
    BOOL changed = self.window.hidden != !visible ||
        self.window.userInteractionEnabled != visible;
    self.window.hidden = !visible;
    self.window.userInteractionEnabled = visible;
    if (!changed) {
        return;
    }
    if (self.landscapeMode) {
        MFLauncherVisibilityLogAppend(@{
            @"kind": @"window-visibility", @"visible": @(visible),
            @"reason": reason ?: @"", @"pandaVisible": @(state.pandaVisible),
            @"systemOccluded": @(state.systemOccluded), @"locked": @(state.locked),
            @"rotationTransitionInFlight": @(self.rotationTransitionInFlight),
            @"orientation": @(self.resolvedDisplayOrientation)
        });
    }
    [self emitInteractionEvent:@"launcher-visual-window-visibility"
                       details:@{
        @"reason": reason ?: @"",
        @"visible": @(visible),
        @"fanVisible": @(state.fanVisible),
        @"fanDismissalInFlight": @(state.fanDismissalInFlight),
        @"morePanelVisible": @(state.morePanelVisible),
        @"pandaVisible": @(state.pandaVisible),
        @"landscapeRailVisible": @(state.landscapeRailVisible),
        @"systemOccluded": @(state.systemOccluded),
        @"locked": @(state.locked),
        @"hiddenForActiveWindow": @(state.hiddenForActiveWindow),
        @"rotationTransitionInFlight": @(self.rotationTransitionInFlight),
        @"nativeOrientationMutation": @NO
    }];
}

- (void)handleRotationTransitionBegan:(BOOL)began size:(CGSize)size {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleRotationTransitionBegan:began size:size];
        });
        return;
    }
    if (began) {
        self.rotationTransitionGeneration += 1;
        self.rotationTransitionInFlight = YES;
        NSUInteger generation = self.rotationTransitionGeneration;
        __weak typeof(self) weakSelf = self;
        // The coordinator's completion is the normal end; a missed completion
        // must not keep the orb hidden.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil && self.rotationTransitionInFlight &&
                self.rotationTransitionGeneration == generation) {
                [self handleRotationTransitionBegan:NO size:size];
            }
        });
    } else if (!self.rotationTransitionInFlight) {
        return;
    } else {
        self.rotationTransitionInFlight = NO;
    }
    [self emitInteractionEvent:@"launcher-rotation-transition"
                       details:@{
        @"began": @(began),
        @"size": NSStringFromCGSize(size),
        @"generation": @(self.rotationTransitionGeneration),
        @"orientation": @(self.resolvedDisplayOrientation),
        @"landscape": @(self.landscapeMode)
    }];
    [self reconcileVisualWindowVisibilityForReason:
        began ? @"rotation-transition-began" : @"rotation-transition-ended"];
}

- (BOOL)isSpringBoardLocked {
    return MFResolveSystemLockState(NULL) !=
        MFSystemLockStateResolutionUnlocked;
}

- (void)emitInteractionEvent:(NSString *)event
                      details:(NSDictionary<NSString *, id> *)details {
    if (event.length == 0) {
        return;
    }
    // Per-frame progress is verbose diagnostics; the other events stay.
    if (MFVerboseLoggingEnabled() || ![event isEqualToString:@"fullscreen-shrink-progress"]) {
        NSLog(@"[MeiFlow] launcher interaction event=%@ details=%@",
              event,
              details ?: @{});
    }
    MFSmallWindowLauncherInteractionHandler handler =
        self.interactionEventHandler;
    if (handler != nil) {
        handler(event, details ?: @{});
    }
}

- (NSArray<NSString *> *)quickItemIdentifiers {
    MFSmallWindowAppCatalog *catalog =
        [MFSmallWindowAppCatalog sharedCatalog];
    [catalog reload];
    return catalog.quickItemIdentifiers;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    NSDictionary<NSString *, id> *recognizer = self.globalCornerPan == nil
        ? @{} : [self.globalCornerPan diagnosticSnapshot];
    MFSmallWindowAppCatalog *catalog =
        [MFSmallWindowAppCatalog sharedCatalog];
    return @{
        @"started": @(self.window != nil),
        @"systemGlobalGestureRouterInstalled": @(
            self.systemGlobalGestureRouterInstalled),
        @"singleRecognizerRegistered": @(self.globalCornerPan != nil),
        @"registrationDetails":
            self.systemGlobalGestureRegistrationDetails ?: @{},
        @"diagnosticArcGuideVisible": @NO,
        @"temporaryGestureBarsVisible": @NO,
        @"globalCornerRadiusPoints":
            @(self.globalCornerPan.effectiveTriggerRadius),
        @"globalGestureRecognizerClass": self.globalCornerPan == nil ? @"" :
            NSStringFromClass(self.globalCornerPan.class),
        @"cornerShape": @"flyme-adaptive-bottom-corner-quarter-circle",
        @"recognizer": recognizer,
        @"fullscreenShrinkGesture": @{
            @"featureMode": @"switch",
            @"runtimeEnabled": @(MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) &&
                MFSmallWindowPreferenceBool(@"FullscreenShrinkGestureEnabledV2", YES)),
            @"registered": @(self.fullscreenShrinkGestureRouterInstalled),
            @"registrationDetails":
                self.fullscreenShrinkGestureRegistrationDetails ?: @{},
            @"recognizer": self.fullscreenShrinkPan == nil ? @{} :
                [self.fullscreenShrinkPan diagnosticSnapshot],
            @"handlerConnected": @(self.fullscreenShrinkProgressHandler != nil)
        },
        @"routerObservedTouch": @(
            [recognizer[@"acceptedTouchCount"] unsignedIntegerValue] > 0),
        @"hiddenForActiveWindow": @(self.hiddenForActiveWindow),
        @"inputSuppressedForTransition": @(
            self.inputSuppressedForTransition),
        @"orientationRoute": !self.orientationRouteResolved
            ? @"unresolved-disabled" : (self.landscapeMode
                ? @"landscape-panda-orb" : @"portrait-bottom-corners"),
        @"orientationResolutionRoute":
            self.orientationResolutionRoute ?: @"",
        @"orientationRouteResolved": @(self.orientationRouteResolved),
        @"interfaceOrientation": @(self.resolvedDisplayOrientation),
        @"orientationRefreshGeneration": @(
            self.orientationRefreshGeneration),
        @"lastOrientationRefreshReason":
            self.lastOrientationRefreshReason ?: @"",
        @"orientationEvidence": self.orientationEvidenceDetails ?: @{},
        @"systemOverlayOcclusion":
            self.systemOverlayOcclusionDetails ?: @{},
        @"pandaOrbVisible": @(!self.pandaOrbButton.hidden),
        @"pandaGeometryResolved": @(self.pandaGeometryResolved),
        @"pandaGeometry": self.pandaGeometryDetails ?: @{},
        @"pandaOrbRevealed": @(self.pandaOrbRevealed),
        @"appSelectionExpanded": @(self.appSelectionExpanded),
        @"outsideTouchObserverRegistered": @(self.pandaOutsideObserverRegistered),
        @"pandaOrbSide": self.pandaOrbOnLeftSide ? @"left" : @"right",
        @"landscapeRailRequestedVisible": @(
            self.landscapeRailRequestedVisible),
        @"landscapeRailVisible": @(self.landscapeRailVisible),
        @"landscapeRailFrame": self.landscapeRailView == nil ? @"" :
            NSStringFromCGRect(self.landscapeRailView.frame),
        @"landscapeRailItemCount": @(self.landscapeRailButtons.count),
        @"landscapeQuickSessionDockVisible": @(
            self.landscapeQuickSessionDockVisible),
        @"fanMenuVisible": @(self.fanMenuVisible),
        @"appPanelVisible": @(self.morePanelController.isVisible),
        @"appPanelManageMode": @(self.morePanelController.isManaging),
        @"morePanel": self.morePanelController == nil ? @{} :
            [self.morePanelController diagnosticSnapshot],
        @"launcherWindowLevel": self.window == nil ? @0 :
            @(self.window.windowLevel),
        @"launcherWindowLevelOffsetFromStableBase":
            self.window == nil ? @0 :
            @(self.window.windowLevel -
                MFSmallWindowStablePresentationBaseWindowLevel()),
        @"launcherWindowElevatedForInteraction": @(
            self.windowElevatedForInteraction),
        @"launcherWindowLevelRoute": self.windowLevelRoute ?: @"",
        @"launcherMadeKeyWindow": @NO,
        @"systemSwitcherVisuallyOccluded": @(
            self.systemSwitcherVisuallyOccluded),
        @"quickItemIdentifiers": catalog.quickItemIdentifiers ?: @[],
        @"quickBundleIdentifiers": catalog.quickBundleIdentifiers ?: @[],
        @"catalogRevision": @(catalog.revision),
        @"inputContract":
            @"portrait-single-stroke-arc-landscape-two-stage-panda;switched-fullscreen-shrink"
    };
}

- (NSString *)eligibleFullscreenShrinkBundleIdentifier {
    // Both switches are read at touch-down: when either is off the recognizer
    // never joins the competition, so the system Home gesture is untouched.
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        !MFSmallWindowPreferenceBool(@"FullscreenShrinkGestureEnabledV2", YES)) {
        return nil;
    }
    if (!self.orientationRouteResolved ||
        self.inputSuppressedForTransition || self.hiddenForActiveWindow ||
        self.fullscreenShrinkProgressHandler == nil ||
        self.fanMenuVisible || self.morePanelController.isVisible ||
        [self isSpringBoardLocked]) {
        return nil;
    }
    NSString *bundleIdentifier = @"";
    MFFrontmostApplicationResolutionState state =
        MFResolveFrontmostApplication(&bundleIdentifier, NULL);
    if (state != MFFrontmostApplicationResolutionStateApplication ||
        bundleIdentifier.length == 0) {
        return nil;
    }
    return bundleIdentifier;
}

- (void)ensureFullscreenShrinkGestureRecognizerInstalled {
    if (self.window == nil || self.fullscreenShrinkGestureRouterInstalled) {
        return;
    }
    CGFloat excludedRadius = self.globalCornerPan == nil
        ? MFSmallWindowCornerTriggerRadiusForBounds(self.rootView.bounds)
        : self.globalCornerPan.effectiveTriggerRadius;
    MFFullscreenShrinkGestureRecognizer *recognizer =
        [[MFFullscreenShrinkGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(handleFullscreenShrinkGesture:)
          bottomBandHeight:44.0
      excludedCornerRadius:excludedRadius];
    __weak typeof(self) weakSelf = self;
    recognizer.targetBundleProvider = ^NSString *{
        return [weakSelf eligibleFullscreenShrinkBundleIdentifier];
    };
    recognizer.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        [weakSelf emitInteractionEvent:event details:details];
    };
    recognizer.intentWillCommitHandler = ^BOOL(MFFullscreenShrinkGestureRecognizer *gesture) {
        __strong typeof(weakSelf) self = weakSelf;
        return gesture == self.fullscreenShrinkPan && self.fullscreenShrinkIntentWillCommitHandler != nil &&
            self.fullscreenShrinkIntentWillCommitHandler(gesture);
    };
    recognizer.candidateSampleHandler = ^(MFFullscreenShrinkGestureRecognizer *gesture) {
        __strong typeof(weakSelf) self = weakSelf;
        if (gesture == self.fullscreenShrinkPan && self.fullscreenShrinkCandidateSampleHandler) {
            self.fullscreenShrinkCandidateSampleHandler(gesture);
        }
    };
    NSDictionary<NSString *, id> *registrationDetails = nil;
    BOOL registered = MFRegisterSystemGlobalGestureRecognizer(
        recognizer, &registrationDetails);
    self.fullscreenShrinkGestureRegistrationDetails = @{
        @"registered": @(registered),
        @"registration": registrationDetails ?: @{},
        @"featureMode": @"switch",
        @"ownershipModel":
            @"delayed-intent-before-system-gesture-assertion",
        @"ordinaryHomeModel":
            @"possible-cannot-prevent-no-assertion-then-fail"
    };
    if (registered) {
        self.fullscreenShrinkPan = recognizer;
        self.fullscreenShrinkGestureRouterInstalled = YES;
        [self emitInteractionEvent:
            @"fullscreen-shrink-gesture-router-installed"
                           details:
            self.fullscreenShrinkGestureRegistrationDetails];
        return;
    }
    [self emitInteractionEvent:
        @"fullscreen-shrink-gesture-router-unavailable"
                       details:self.fullscreenShrinkGestureRegistrationDetails];
    self.fullscreenShrinkInstallGeneration += 1;
    NSUInteger generation = self.fullscreenShrinkInstallGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.fullscreenShrinkInstallGeneration == generation) {
            [self ensureFullscreenShrinkGestureRecognizerInstalled];
        }
    });
}

- (void)ensureGlobalGestureRecognizersInstalled {
    if (self.window == nil || self.systemGlobalGestureRouterInstalled) {
        return;
    }
    NSDictionary<NSString *, id> *registrationDetails = nil;
    BOOL registered = self.globalCornerPan != nil;
    if (!registered) {
        // A zero configured radius selects the device-relative Flyme corner
        // geometry. The recognizer registration/assertion/reset contract is
        // deliberately independent from the product geometry.
        MFSystemCornerPanGestureRecognizer *pan =
            [[MFSystemCornerPanGestureRecognizer alloc]
                initWithTarget:self
                        action:@selector(handleCornerPan:)
                 triggerRadius:0.0];
        __weak typeof(self) weakSelf = self;
        pan.eligibilityHandler = ^BOOL{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) {
                return NO;
            }
            [self refreshOrientationForReason:@"global-corner-touch-down"];
            NSString *lockRoute = nil;
            MFSystemLockStateResolution lockState =
                MFResolveSystemLockState(&lockRoute);
            BOOL locked = lockState !=
                MFSystemLockStateResolutionUnlocked;
            NSDictionary<NSString *, id> *systemOverlayDetails = nil;
            BOOL systemOverlayOccluding =
                MFSystemOverlayBlocksLauncherInput(
                    lockState == MFSystemLockStateResolutionUnlocked,
                    &systemOverlayDetails);
            self.systemOverlayOcclusionDetails =
                systemOverlayDetails ?: @{};
            if (systemOverlayOccluding ||
                self.systemSwitcherVisuallyOccluded) {
                return NO;
            }
            MFSmallWindowLauncherOrientationDecision decision = {
                self.orientationRouteResolved,
                self.landscapeMode
            };
            return MFSmallWindowLauncherPortraitCornerGestureAllowed(
                decision,
                MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES),
                MFSmallWindowPreferenceBool(@"EdgeGestureEnabled", YES),
                self.hiddenForActiveWindow,
                self.fanMenuVisible,
                self.morePanelController.isVisible,
                locked
            );
        };
        pan.interactionEventHandler = ^(
            NSString *event,
            NSDictionary<NSString *, id> *details
        ) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) {
                return;
            }
            NSDictionary<NSString *, id> *eventDetails = details ?: @{};
            if ([event isEqualToString:@"global-corner-touch-rejected"]) {
                BOOL smallWindowEnabled = MFSmallWindowPreferenceBool(
                    @"SmallWindowEnabled", YES);
                BOOL edgeGestureEnabled = MFSmallWindowPreferenceBool(
                    @"EdgeGestureEnabled", YES);
                BOOL locked = [self isSpringBoardLocked];
                BOOL overlayOccluding = [
                    self.systemOverlayOcclusionDetails[
                        @"blocksLauncherInput"]
                        boolValue];
                NSString *rejectGate = @"unknown";
                if (locked) {
                    rejectGate = @"springboard-locked";
                } else if (self.systemSwitcherVisuallyOccluded) {
                    rejectGate = @"app-switcher-visual-occlusion";
                } else if (overlayOccluding) {
                    rejectGate = @"system-overlay";
                } else if (!self.orientationRouteResolved) {
                    rejectGate = @"orientation-unresolved";
                } else if (self.landscapeMode) {
                    rejectGate = @"landscape";
                } else if (!smallWindowEnabled) {
                    rejectGate = @"small-window-disabled";
                } else if (!edgeGestureEnabled) {
                    rejectGate = @"edge-gesture-disabled";
                } else if (self.hiddenForActiveWindow) {
                    rejectGate = @"hidden-for-active-window";
                } else if (self.fanMenuVisible) {
                    rejectGate = @"fan-visible";
                } else if (self.morePanelController.isVisible) {
                    rejectGate = @"more-panel-visible";
                }
                NSDictionary<NSString *, id> *orientationEvidence =
                    self.orientationEvidenceDetails ?: @{};
                NSDictionary<NSString *, id> *bridge =
                    [orientationEvidence[@"bridge"]
                        isKindOfClass:NSDictionary.class]
                        ? orientationEvidence[@"bridge"] : @{};
                NSArray<NSDictionary<NSString *, id> *> *overlayCandidates =
                    [self.systemOverlayOcclusionDetails[@"candidates"]
                        isKindOfClass:NSArray.class]
                        ? self.systemOverlayOcclusionDetails[@"candidates"]
                        : @[];
                NSString *overlayClass = @"";
                for (NSDictionary<NSString *, id> *candidate
                        in overlayCandidates) {
                    if ([candidate[@"occluding"] boolValue]) {
                        overlayClass = [candidate[@"class"]
                            isKindOfClass:NSString.class]
                            ? candidate[@"class"] : @"";
                        break;
                    }
                }
                [self emitInteractionEvent:
                    @"global-corner-touch-rejected-summary"
                                   details:@{
                    @"rejectGate": rejectGate,
                    @"candidateSide": eventDetails[@"candidateSide"] ?: @"",
                    @"frontmostState":
                        orientationEvidence[@"frontmostState"] ?: @"",
                    @"frontmostBundleIdentifier":
                        orientationEvidence[@"frontmostBundleIdentifier"] ?: @"",
                    @"systemOrientationState":
                        orientationEvidence[@"systemOrientationState"] ?: @"",
                    @"bridgeBundleIdentifier":
                        bridge[@"bundleIdentifier"] ?: @"",
                    @"bridgeFresh": bridge[@"fresh"] ?: @NO,
                    @"bridgeBundleMatches":
                        bridge[@"bundleMatches"] ?: @NO,
                    @"overlayRoute":
                        self.systemOverlayOcclusionDetails[@"route"] ?: @"",
                    @"overlayClass": overlayClass,
                    @"inputSuppressedForTransition":
                        @(self.inputSuppressedForTransition),
                    @"orientationRefreshGeneration":
                        @(self.orientationRefreshGeneration)
                }];
                NSMutableDictionary<NSString *, id> *augmented =
                    [eventDetails mutableCopy];
                augmented[@"orientationRouteResolved"] = @(
                    self.orientationRouteResolved);
                augmented[@"landscapeMode"] = @(self.landscapeMode);
                augmented[@"orientationResolutionRoute"] =
                    self.orientationResolutionRoute ?: @"";
                augmented[@"orientationRefreshGeneration"] = @(
                    self.orientationRefreshGeneration);
                augmented[@"lastOrientationRefreshReason"] =
                    self.lastOrientationRefreshReason ?: @"";
                augmented[@"orientationEvidence"] =
                    self.orientationEvidenceDetails ?: @{};
                augmented[@"systemOverlayOcclusion"] =
                    self.systemOverlayOcclusionDetails ?: @{};
                augmented[@"smallWindowEnabled"] = @(smallWindowEnabled);
                augmented[@"edgeGestureEnabled"] = @(edgeGestureEnabled);
                augmented[@"hiddenForActiveWindow"] = @(
                    self.hiddenForActiveWindow);
                augmented[@"inputSuppressedForTransition"] = @(
                    self.inputSuppressedForTransition);
                augmented[@"fanMenuVisible"] = @(self.fanMenuVisible);
                augmented[@"appPanelVisible"] = @(
                    self.morePanelController.isVisible);
                augmented[@"springBoardLocked"] = @(locked);
                eventDetails = [augmented copy];
            }
            [self emitInteractionEvent:event details:eventDetails];
        };
        registered = MFRegisterSystemGlobalGestureRecognizer(
            pan, &registrationDetails);
        if (registered) {
            self.globalCornerPan = pan;
        }
    }
    self.systemGlobalGestureRegistrationDetails = @{
        @"singleRecognizer": registrationDetails ?: @{},
        @"registered": @(registered),
        @"routerContract":
            @"system-manager-custom-pan-touch-down-latch",
        @"triggerGeometry":
            @"flyme-adaptive-bottom-corner-quarter-circle",
        @"triggerRadiusMode": @"device-relative"
    };
    if (registered) {
        self.systemGlobalGestureRouterInstalled = YES;
        [self emitInteractionEvent:@"global-gesture-router-installed"
                           details:self.systemGlobalGestureRegistrationDetails];
        [self reloadPreferences];
        return;
    }
    [self emitInteractionEvent:@"global-gesture-router-unavailable"
                       details:self.systemGlobalGestureRegistrationDetails];
    self.globalGestureInstallGeneration += 1;
    NSUInteger generation = self.globalGestureInstallGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.globalGestureInstallGeneration == generation) {
            [self ensureGlobalGestureRecognizersInstalled];
        }
    });
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (UIButton *)applicationButtonForBundleIdentifier:(NSString *)bundleIdentifier
                                               size:(CGFloat)size {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.bounds = CGRectMake(0.0, 0.0, size, size);
    button.backgroundColor = UIColor.secondarySystemBackgroundColor;
    button.layer.cornerRadius = size * 0.5;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.22;
    button.layer.shadowRadius = 7.0;
    button.layer.shadowOffset = CGSizeMake(0.0, 3.0);
    button.accessibilityIdentifier = bundleIdentifier;
    UIImage *icon = MFApplicationIconImage(bundleIdentifier);
    if (icon != nil) {
        [button setImage:icon forState:UIControlStateNormal];
        button.imageView.contentMode = UIViewContentModeScaleAspectFill;
        button.imageView.layer.cornerRadius = size * 0.5;
        button.imageView.layer.cornerCurve = kCACornerCurveContinuous;
        button.imageView.clipsToBounds = YES;
    } else {
        [button setImage:[UIImage systemImageNamed:@"app.fill"]
                forState:UIControlStateNormal];
        button.tintColor = UIColor.systemGrayColor;
        button.imageEdgeInsets = UIEdgeInsetsMake(size * 0.20,
                                                  size * 0.20,
                                                  size * 0.20,
                                                  size * 0.20);
    }
    return button;
}

- (UIButton *)quickItemButtonForIdentifier:(NSString *)identifier
                                       size:(CGFloat)size {
    MFSmallWindowQuickItem *item =
        [MFSmallWindowQuickItemProvider.sharedProvider
            itemForIdentifier:identifier];
    NSString *bundleIdentifier = item.bundleIdentifier ?:
        MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier);
    UIButton *button = nil;
    if (bundleIdentifier.length > 0) {
        button = [self applicationButtonForBundleIdentifier:bundleIdentifier
                                                       size:size];
    } else {
        button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.bounds = CGRectMake(0.0, 0.0, size, size);
        button.backgroundColor = MFSmallWindowFunctionTintColor(item.functionIdentifier);
        button.layer.cornerRadius = size * 0.5;
        button.layer.shadowColor = UIColor.blackColor.CGColor;
        button.layer.shadowOpacity = 0.22;
        button.layer.shadowRadius = 7.0;
        button.layer.shadowOffset = CGSizeMake(0.0, 3.0);
        UIImage *image = [UIImage systemImageNamed:
            item.systemImageName ?: @"sparkles"];
        [button setImage:image forState:UIControlStateNormal];
        button.tintColor = UIColor.whiteColor;
        button.imageEdgeInsets = UIEdgeInsetsMake(size * 0.21,
                                                  size * 0.21,
                                                  size * 0.21,
                                                  size * 0.21);
    }
    button.accessibilityIdentifier = identifier;
    button.accessibilityLabel = item.displayName ?: identifier;
    return button;
}

- (UIButton *)moreButtonWithSize:(CGFloat)size {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.bounds = CGRectMake(0.0, 0.0, size, size);
    button.backgroundColor = [UIColor colorWithRed:0.13
                                             green:0.48
                                              blue:0.98
                                             alpha:0.98];
    button.layer.cornerRadius = size * 0.5;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.20;
    button.layer.shadowRadius = 7.0;
    button.layer.shadowOffset = CGSizeMake(0.0, 3.0);
    [button setTitle:@"…" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:25.0
                                               weight:UIFontWeightSemibold];
    button.titleEdgeInsets = UIEdgeInsetsMake(-8.0, 0.0, 0.0, 0.0);
    button.accessibilityIdentifier = MFLauncherMoreItemIdentifier;
    return button;
}

#pragma clang diagnostic pop

- (void)start {
    if (self.window != nil) {
        [self reloadPreferences];
        return;
    }
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        NSLog(@"[MeiFlow] launcher stage=deferred reason=no-main-window-scene");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    // 458: the window lives in the screen's fixed (portrait) coordinate
    // space and keeps that frame; see MFLauncherRootViewController.
    UIScreen *creationScreen = scene.screen ?: UIScreen.mainScreen;
    CGRect fixedBounds = creationScreen.fixedCoordinateSpace.bounds;
    if (CGRectIsEmpty(fixedBounds)) {
        fixedBounds = scene.coordinateSpace.bounds;
    }
    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:scene];
    window.frame = fixedBounds;
    self.lastSceneBounds = scene.coordinateSpace.bounds;
    window.backgroundColor = UIColor.clearColor;
    // 455 (B32): a UIView is opaque by default even with a clear background;
    // UIKit's rotation animation snapshots an opaque-flagged window with its
    // transparent area black, which was the black canvas on every 180° flip
    // (453 proved the window's rotation is the source by hiding it).
    window.opaque = NO;
    window.windowLevel = MFSmallWindowStablePresentationBaseWindowLevel() +
        MFSmallWindowLauncherWindowLevelOffsetForState(
            MFSmallWindowLauncherWindowLevelStateNone);

    MFLauncherRootViewController *rootController = [MFLauncherRootViewController new];
    __weak typeof(self) weakRotationSelf = self;
    rootController.rotationTransitionHandler = ^(BOOL began, CGSize size) {
        [weakRotationSelf handleRotationTransitionBegan:began size:size];
    };
    rootController.view.backgroundColor = UIColor.clearColor;
    rootController.view.opaque = NO;
    rootController.view.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;

    UIButton *pandaOrb = [UIButton buttonWithType:UIButtonTypeCustom];
    pandaOrb.bounds = CGRectMake(0.0,
                                 0.0,
                                 MFLauncherPandaOrbSize,
                                 MFLauncherPandaOrbSize);
    BOOL customOrbImage = MFLauncherApplyOrbImage(pandaOrb);
    NSLog(@"[MeiFlow] launcher event=orb-image-applied custom=%d reason=start", customOrbImage);
    pandaOrb.layer.cornerRadius = MFLauncherPandaOrbSize * 0.5;
    pandaOrb.layer.shadowColor = UIColor.blackColor.CGColor;
    pandaOrb.layer.shadowOpacity = 0.26;
    pandaOrb.layer.shadowRadius = 8.0;
    pandaOrb.layer.shadowOffset = CGSizeMake(0.0, 3.0);
    pandaOrb.accessibilityLabel = @"魅流小窗应用";
    pandaOrb.accessibilityHint = @"向内滑动展开应用选择，点击外部收回贴边";
    UIPanGestureRecognizer *orbPan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePandaOrbPan:)];
    [pandaOrb addGestureRecognizer:orbPan];
    pandaOrb.hidden = YES;
    [rootController.view addSubview:pandaOrb];

    self.window = window;
    self.rootView = rootController.view;
    self.pandaOrbButton = pandaOrb;
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self, MFLauncherOrbImageChanged,
        CFSTR(MF_NOTIFY_LAUNCHER_ORB_IMAGE_CHANGED), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    MFSmallWindowMorePanelController *morePanel =
        [[MFSmallWindowMorePanelController alloc]
            initWithHostView:rootController.view];
    __weak typeof(self) weakSelf = self;
    morePanel.selectionHandler = ^(NSString *quickItemIdentifier) {
        __strong typeof(weakSelf) self = weakSelf;
        [self handleMorePanelSelection:quickItemIdentifier];
    };
    morePanel.eventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        [self emitInteractionEvent:event details:details];
    };
    morePanel.visibilityHandler = ^(BOOL visible) {
        __strong typeof(weakSelf) self = weakSelf;
        [self reconcileLauncherWindowLevelForReason:visible
            ? @"more-panel-opened" : @"more-panel-dismissed"];
        [self reconcileVisualWindowVisibilityForReason:visible
            ? @"more-panel-opened" : @"more-panel-dismissed"];
        [self updateMorePanelDismissInput];
        if (!visible && self.landscapeMode && self.pandaOrbRevealed) {
            [self setPandaOrbRevealed:NO
                             animated:YES
                               reason:@"assistant-panel-dismissed"];
        }
    };
    self.morePanelController = morePanel;
    self.fanButtons = @[];
    self.fanHitFrames = @[];
    self.windowElevatedForInteraction = NO;
    self.windowLevelRoute =
        @"baseline-below-meiflow-shells-passthrough";
    self.orientationResolutionRoute = @"not-resolved";
    NSString *initialOrientationRoute = nil;
    BOOL initialOrientationResolved = NO;
    UIInterfaceOrientation initialInterfaceOrientation =
        UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *initialOrientationEvidence = nil;
    self.landscapeMode = MFLauncherForegroundIsLandscape(
        &initialOrientationResolved,
        &initialInterfaceOrientation,
        &initialOrientationRoute,
        &initialOrientationEvidence
    );
    self.orientationRouteResolved = initialOrientationResolved;
    self.resolvedDisplayOrientation = initialInterfaceOrientation;
    self.orientationResolutionRoute = initialOrientationRoute ?: @"";
    self.orientationEvidenceDetails = initialOrientationEvidence ?: @{};
    self.lastOrientationRefreshReason = @"launcher-start";
    self.orientationRefreshGeneration = 1;
    self.pandaOrbOnLeftSide = YES;
    self.pandaOrbRevealed = NO;
    // Mount the transparent root hierarchy before requiring window-backed
    // coordinate conversions. Every visual child is still hidden here.
    self.window.hidden = NO;
    [self.window layoutIfNeeded];
    [self layoutLauncherViews];
    [self reloadPreferences];
    [self ensurePandaOutsideObserverInstalled];
    [self ensureGlobalGestureRecognizersInstalled];
    [self ensureFullscreenShrinkGestureRecognizerInstalled];
    [self reconcileVisualWindowVisibilityForReason:@"launcher-started"];
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(foregroundStateDidChange:)
               name:MFSceneStateDidChangeNotification
             object:nil];
    // 454: the lock state is one of the two inputs of the orb decision that
    // change at runtime, and nothing re-read it after an unlock unless a
    // front-display or App-bridge event happened to follow. Re-evaluate on
    // every lock-state change.
    if (self.lockStateNotifyToken <= 0) {
        __weak typeof(self) weakLockSelf = self;
        int token = 0;
        uint32_t status = notify_register_dispatch("com.apple.springboard.lockstate", &token,
            dispatch_get_main_queue(), ^(__unused int t) {
                [weakLockSelf reloadPreferencesForReason:@"lock-state-changed"];
            });
        self.lockStateNotifyToken = status == NOTIFY_STATUS_OK ? token : 0;
        NSLog(@"[MeiFlow] launcher lock-state-observer-v454 status=%u", status);
    }
    NSLog(@"[MeiFlow] launcher stage=started passthrough=yes route=%@",
          !self.orientationRouteResolved ? @"unresolved-disabled" :
            (self.landscapeMode ? @"landscape-panda" : @"portrait-corners"));
}

- (void)foregroundStateDidChange:(NSNotification *)notification {
    (void)notification;
    [self refreshOrientationForReason:@"foreground-bridge-state-changed"];
}

- (void)refreshOrientationForReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshOrientationForReason:reason];
        });
        return;
    }
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    CGRect bounds = scene == nil ? self.window.bounds :
        scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(bounds)) {
        bounds = UIScreen.mainScreen.bounds;
    }
    NSString *previousRoute = self.orientationResolutionRoute ?: @"";
    BOOL previousResolved = self.orientationRouteResolved;
    BOOL previousLandscape = self.landscapeMode;
    UIInterfaceOrientation previousInterfaceOrientation =
        self.resolvedDisplayOrientation;
    NSString *resolutionRoute = nil;
    NSDictionary<NSString *, id> *orientationEvidence = nil;
    BOOL resolved = NO;
    UIInterfaceOrientation interfaceOrientation =
        UIInterfaceOrientationUnknown;
    BOOL landscape = MFLauncherForegroundIsLandscape(
        &resolved,
        &interfaceOrientation,
        &resolutionRoute,
        &orientationEvidence);
    BOOL routeChanged = landscape != previousLandscape ||
        resolved != previousResolved ||
        interfaceOrientation != previousInterfaceOrientation;
    BOOL resolutionSourceChanged = ![previousRoute isEqualToString:
        resolutionRoute ?: @""];
    // 458: the scene bounds (portrait ↔ landscape) still drive a relayout,
    // but the window frame is never rewritten from them: the window is
    // portrait-locked and UIKit keeps it in the fixed coordinate space.
    BOOL boundsChanged = self.window != nil &&
        !CGRectEqualToRect(self.lastSceneBounds, bounds);
    BOOL pandaGeometryChanged = resolved && landscape &&
        (!self.pandaGeometryResolved || !CGRectEqualToRect(self.pandaDisplayBounds,
            UIScreen.mainScreen.coordinateSpace.bounds));

    self.orientationRefreshGeneration += 1;
    self.lastOrientationRefreshReason = reason ?: @"unknown";
    self.orientationResolutionRoute = resolutionRoute ?: @"";
    self.orientationEvidenceDetails = orientationEvidence ?: @{};
    self.orientationRouteResolved = resolved;
    self.landscapeMode = landscape;
    self.resolvedDisplayOrientation = interfaceOrientation;
    MFNoteMainDisplayInterfaceOrientation(interfaceOrientation);
    if (routeChanged) {
        [self hideFanMenuAnimated:NO];
        [self.morePanelController dismissAnimated:NO];
        [self setLandscapeRailRequestedVisible:NO animated:NO reason:@"orientation-route-changed"];
        self.pandaOrbRevealed = NO;
        self.landscapeRailRequestedVisible = NO;
        self.landscapeRailVisible = NO;
        self.landscapeRailView.hidden = YES;
    }
    if (!CGRectIsEmpty(bounds)) {
        self.lastSceneBounds = bounds;
    }
    if (routeChanged || boundsChanged || pandaGeometryChanged) {
        [self layoutLauncherViews];
        [self reloadPreferences];
        [self reconcileLauncherWindowLevelForReason:
            @"orientation-route-refreshed"];
        NSLog(@"[MeiFlow] launcher panda stage=layout-v293 reason=%@ orientation=%ld landscape=%d physical=%@ rootAttached=%d geometryResolved=%d pandaHidden=%d windowHidden=%d level=%.2f pandaCenter=%@",
            reason ?: @"",(long)self.resolvedDisplayOrientation,self.landscapeMode,
            NSStringFromCGRect(UIScreen.mainScreen.coordinateSpace.bounds),self.rootView.window==self.window,
            self.pandaGeometryResolved,self.pandaOrbButton.hidden,self.window.hidden,self.window.windowLevel,
            NSStringFromCGPoint(self.pandaOrbButton.center));
    }

    if (self.landscapeMode && !self.pandaGeometryResolved) {
        [self retryPandaGeometryForGeneration:self.orientationRefreshGeneration attempt:0];
    }
    [self ensurePandaOutsideObserverInstalled];
    NSDictionary<NSString *, id> *eventDetails = @{
        @"reason": reason ?: @"unknown",
        @"generation": @(self.orientationRefreshGeneration),
        @"changed": @(routeChanged || resolutionSourceChanged ||
            boundsChanged),
        @"previousResolved": @(previousResolved),
        @"previousLandscape": @(previousLandscape),
        @"previousInterfaceOrientation": @(
            previousInterfaceOrientation),
        @"previousResolutionRoute": previousRoute,
        @"resolved": @(resolved),
        @"landscape": @(landscape),
        @"interfaceOrientation": @(interfaceOrientation),
        @"route": !resolved ? @"unresolved-disabled" : (landscape
            ? @"landscape-panda-orb" : @"portrait-bottom-corners"),
        @"orientationResolutionRoute":
            self.orientationResolutionRoute ?: @"",
        @"bounds": NSStringFromCGRect(bounds),
        @"windowBounds": NSStringFromCGRect(self.window.bounds),
        @"windowLockedPortrait": @YES,
        @"displayTransform": self.lastDisplayTransform ?: @"",
        @"evidence": self.orientationEvidenceDetails ?: @{}
    };
    if ([reason isEqualToString:@"front-display-did-change"]) {
        [self emitInteractionEvent:@"launcher-front-display-refresh"
                           details:eventDetails];
    }
    if (routeChanged || resolutionSourceChanged) {
        [self emitInteractionEvent:@"launcher-orientation-route-changed"
                           details:eventDetails];
    }
    // 454: an unresolved verdict (conflicting or unavailable orientation
    // sources, or an App bridge not yet matching) falls closed and hid the
    // orb until the next external event. Re-sample a bounded number of times
    // while an App is in front; a resolved verdict or any other refresh ends
    // the series.
    BOOL frontmostApplication =
        [self.orientationEvidenceDetails[@"frontmostStateValue"] integerValue] ==
            (NSInteger)MFFrontmostApplicationResolutionStateApplication;
    if (!resolved && frontmostApplication) {
        if (![reason isEqualToString:@"unresolved-resample"]) {
            self.orientationResampleAttempt = 0;
        }
        [self scheduleOrientationResampleAfterGeneration:self.orientationRefreshGeneration];
    } else {
        self.orientationResampleAttempt = 0;
    }
}

- (void)scheduleOrientationResampleAfterGeneration:(NSUInteger)generation {
    static NSTimeInterval const delays[] = {0.3, 0.6, 1.2, 2.4};
    NSUInteger attempt = self.orientationResampleAttempt;
    if (attempt >= 4) {
        return;
    }
    self.orientationResampleAttempt = attempt + 1;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delays[attempt] * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.orientationRouteResolved ||
            self.orientationRefreshGeneration != generation) {
            return;
        }
        [self refreshOrientationForReason:@"unresolved-resample"];
    });
}

- (void)layoutLauncherViews {
    CGRect bounds = self.rootView.bounds;
    if (CGRectIsEmpty(bounds)) {
        bounds = self.window.bounds;
    }
    if (CGRectIsEmpty(bounds)) {
        return;
    }
    self.pandaGeometryResolved = NO;
    self.pandaDisplayBounds = CGRectZero;
    self.pandaSafeDisplayBounds = CGRectZero;
    self.pandaGeometryDetails = @{
        @"resolved": @NO,
        @"reason": self.landscapeMode
            ? @"coordinate-space-contract-unresolved"
            : @"portrait-route"
    };
    if (self.landscapeMode) {
        // Landscape Workspace is a fixed physical-left composition: Panda,
        // App/Quick Session rail, then the Lightweight shell slot.
        self.pandaOrbOnLeftSide = YES;
        CGRect displayBounds = CGRectZero;
        CGRect safeDisplayBounds = CGRectZero;
        NSDictionary<NSString *, id> *geometryDetails = nil;
        BOOL geometryResolved = MFLauncherPandaDisplayGeometry(
            self.rootView,
            self.window,
            self.resolvedDisplayOrientation,
            &displayBounds,
            &safeDisplayBounds,
            &geometryDetails);
        self.pandaGeometryResolved = geometryResolved;
        self.pandaGeometryDetails = geometryDetails ?: @{};
        if (geometryResolved) {
            self.pandaDisplayBounds = displayBounds;
            self.pandaSafeDisplayBounds = safeDisplayBounds;
            CGFloat half = MFLauncherPandaOrbSize * 0.5;
            CGFloat minimumY = CGRectGetMinY(safeDisplayBounds) + half + 6.0;
            CGFloat maximumY = CGRectGetMaxY(safeDisplayBounds) - half - 6.0;
            CGFloat yRatio = MFLauncherClamp(
                MFSmallWindowPreferenceCGFloat(
                    @"LandscapePandaOrbYRatio", MF_SMALL_WINDOW_DEFAULT_PANDA_Y_RATIO),
                0.0,
                1.0);
            CGFloat displayY = MFLauncherClamp(
                CGRectGetMinY(displayBounds) +
                    yRatio * CGRectGetHeight(displayBounds),
                minimumY,
                maximumY);
            MFSmallWindowLandscapeWorkspaceGeometry railGeometry =
                MFSmallWindowCalculateLandscapeWorkspaceGeometry(
                    (MFSmallWindowGeometryRect){displayBounds.origin.x,displayBounds.origin.y,displayBounds.size.width,displayBounds.size.height},
                    (MFSmallWindowGeometrySize){393,852});
            CGFloat expandedX = railGeometry.launcherRailFrame.x + railGeometry.launcherRailFrame.width*0.5;
            CGFloat expandedY = CGRectGetMinY(displayBounds)+half+6.0;
            CGPoint displayCenter = self.pandaOrbRevealed
                ? CGPointMake(expandedX,expandedY)
                : CGPointMake(CGRectGetMinX(displayBounds),displayY);
            UIScreen *screen = self.window.windowScene.screen ?:
                UIScreen.mainScreen;
            self.pandaOrbButton.center = [self.rootView
                convertPoint:displayCenter
                fromCoordinateSpace:screen.coordinateSpace];
        }
    }
    CGAffineTransform contentRotation = CGAffineTransformIdentity;
    if (self.landscapeMode && self.pandaGeometryResolved) {
        UIScreen *screen = self.window.windowScene.screen ?:
            UIScreen.mainScreen;
        NSDictionary<NSString *, id> *mappingDetails = nil;
        BOOL mappingResolved = MFSmallWindowResolveDisplayTransformForView(
            self.rootView, screen, &contentRotation, &mappingDetails);
        if (!mappingResolved) {
            self.pandaGeometryResolved = NO;
            self.pandaGeometryDetails = mappingDetails ?: @{};
            contentRotation = CGAffineTransformIdentity;
        }
        self.lastDisplayTransform = mappingResolved
            ? NSStringFromCGAffineTransform(contentRotation)
            : [NSString stringWithFormat:@"unresolved:%@", mappingDetails[@"reason"] ?: @""];
    }
    self.pandaOrbButton.imageView.transform = contentRotation;
    self.pandaOrbButton.titleLabel.transform = contentRotation;
    [self layoutLandscapeRail];
    self.pandaOrbButton.alpha = self.landscapeRailVisible ? 1.0 :
        (self.pandaOrbRevealed ? 1.0 : MFLauncherPandaHiddenAlpha);
    [self layoutMorePanelForCurrentOrientation];
}

- (void)layoutMorePanelForCurrentOrientation {
    if (self.morePanelController == nil || self.rootView == nil) {
        return;
    }
    UIControl *backdrop = self.morePanelController.backdropView;
    backdrop.transform = CGAffineTransformIdentity;
    if (self.landscapeMode && self.pandaGeometryResolved) {
        CGRect displayBounds = self.pandaDisplayBounds;
        CGRect physicalBounds = CGRectMake(
            0.0, 0.0,
            CGRectGetWidth(displayBounds),
            CGRectGetHeight(displayBounds));
        [self.morePanelController layoutInBounds:physicalBounds
                                       safeInsets:UIEdgeInsetsZero
                                        landscape:YES
                                 preferredLeftSide:YES];
        UIScreen *screen = self.window.windowScene.screen ?:
            UIScreen.mainScreen;
        CGPoint physicalCenter = CGPointMake(
            CGRectGetMidX(displayBounds), CGRectGetMidY(displayBounds));
        backdrop.bounds = physicalBounds;
        backdrop.center = [self.rootView
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
        CGAffineTransform displayTransform = CGAffineTransformIdentity;
        NSDictionary<NSString *, id> *mappingDetails = nil;
        if (!MFSmallWindowResolveDisplayTransformForView(
                self.rootView,
                screen,
                &displayTransform,
                &mappingDetails)) {
            [self.morePanelController dismissAnimated:NO];
            self.pandaGeometryResolved = NO;
            self.pandaGeometryDetails = mappingDetails ?: @{};
            return;
        }
        backdrop.transform = displayTransform;
    } else {
        [self.morePanelController layoutInBounds:self.rootView.bounds
                                       safeInsets:self.window.safeAreaInsets
                                        landscape:NO
                                 preferredLeftSide:self.pandaOrbOnLeftSide];
    }
}

- (NSArray<NSValue *> *)globalManagementInputRects {
    if (self.window == nil || self.window.hidden || self.systemSwitcherVisuallyOccluded) return @[];
    id<UICoordinateSpace> space=self.window.screen.coordinateSpace;
    if (space == nil) return @[];
    if (self.morePanelController.isVisible || self.fanMenuVisible) {
        return @[[NSValue valueWithCGRect:space.bounds]];
    }
    NSMutableArray *rects=[NSMutableArray array];
    for (UIView *view in @[self.pandaOrbButton ?: [NSNull null], self.landscapeRailView ?: [NSNull null]]) {
        if (![view isKindOfClass:UIView.class] || view.hidden || view.alpha<=0.01 || !view.userInteractionEnabled) continue;
        [rects addObject:[NSValue valueWithCGRect:[view convertRect:view.bounds toCoordinateSpace:space]]];
    }
    return rects;
}

- (void)reloadPreferencesForReason:(NSString *)reason {
    self.lastPreferencesReloadReason = reason ?: @"";
    [self reloadPreferences];
    self.lastPreferencesReloadReason = nil;
}

- (void)reloadPreferences {
    [[MFSmallWindowAppCatalog sharedCatalog] reload];
    BOOL enabled = MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES);
    BOOL orbEnabled = MFSmallWindowPreferenceBool(@"FloatingOrbEnabled", YES);
    BOOL edgeEnabled = MFSmallWindowPreferenceBool(@"EdgeGestureEnabled", YES);
    NSString *lockRoute = nil;
    BOOL locked = MFResolveSystemLockState(&lockRoute) !=
        MFSystemLockStateResolutionUnlocked;
    BOOL showPanda = enabled && orbEnabled && self.landscapeMode &&
        self.orientationRouteResolved &&
        self.pandaGeometryResolved &&
        !self.hiddenForActiveWindow && !locked;
    // 454: every change of the orb decision while a landscape App is in front
    // is kept on disk with its inputs, so a vanished orb can be explained
    // after the fact without a window session flushing the launcher events.
    if (self.landscapeMode &&
        (!self.lastShowPandaDecisionValid || self.lastShowPandaDecision != showPanda)) {
        self.lastShowPandaDecisionValid = YES;
        self.lastShowPandaDecision = showPanda;
        MFLauncherVisibilityLogAppend(@{
            @"kind": @"orb-decision",
            @"showPanda": @(showPanda),
            @"reason": self.lastPreferencesReloadReason ?: (self.lastOrientationRefreshReason ?: @""),
            @"enabled": @(enabled), @"orbEnabled": @(orbEnabled),
            @"landscape": @(self.landscapeMode),
            @"routeResolved": @(self.orientationRouteResolved),
            @"route": self.orientationResolutionRoute ?: @"",
            @"orientation": @(self.resolvedDisplayOrientation),
            @"geometryResolved": @(self.pandaGeometryResolved),
            @"geometryReason": self.pandaGeometryDetails[@"reason"] ?: @"",
            @"windowBounds": NSStringFromCGRect(self.window.bounds),
            @"displayTransform": self.lastDisplayTransform ?: @"",
            @"locked": @(locked), @"lockRoute": lockRoute ?: @"",
            @"occluded": @(self.systemSwitcherVisuallyOccluded),
            @"rotationTransitionInFlight": @(self.rotationTransitionInFlight),
            @"hiddenForActiveWindow": @(self.hiddenForActiveWindow)
        });
    }
    if (!showPanda && self.appSelectionExpanded) {
        [self updatePandaSelectionState:NO];
        [self layoutLandscapeRail];
    }
    self.pandaOrbButton.hidden = !showPanda;
    self.pandaOrbButton.userInteractionEnabled = showPanda;
    self.pandaOrbButton.alpha = self.landscapeRailVisible ||
        self.pandaOrbRevealed ? 1.0 : MFLauncherPandaHiddenAlpha;
    [self synchronizeLandscapeRailCatalog];
    if (self.landscapeRailVisible) [self layoutLandscapeRail];

    BOOL portraitRouteUnavailable = !enabled || !edgeEnabled ||
        !self.orientationRouteResolved || self.landscapeMode ||
        self.hiddenForActiveWindow || locked;
    if (portraitRouteUnavailable) {
        [self hideFanMenuAnimated:NO];
    }
    BOOL launcherInteractionUnavailable = !enabled ||
        !self.orientationRouteResolved || self.hiddenForActiveWindow || locked ||
        (self.landscapeMode
            ? (!orbEnabled || !self.pandaGeometryResolved)
            : !edgeEnabled);
    if (launcherInteractionUnavailable) {
        [self.morePanelController dismissAnimated:NO];
        if (self.pandaOrbRevealed) {
            self.pandaOrbRevealed = NO;
            [self layoutLauncherViews];
        }
    }
    [self reconcileLauncherWindowLevelForReason:@"preferences-reloaded"];
    [self reconcileVisualWindowVisibilityForReason:@"preferences-reloaded"];
    [self ensureFullscreenShrinkGestureRecognizerInstalled];
}

- (void)setHiddenForActiveWindow:(BOOL)hidden {
    _hiddenForActiveWindow = hidden;
    [self reloadPreferences];
}

- (void)setInputSuppressedForTransition:(BOOL)suppressed {
    _inputSuppressedForTransition = suppressed;
    [self reloadPreferences];
}

- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                   reason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf setSystemSwitcherVisuallyOccluded:occluded
                                                  reason:reason];
        });
        return;
    }
    if (self.systemSwitcherVisuallyOccluded == occluded) {
        return;
    }
    self.systemSwitcherVisuallyOccluded = occluded;
    if (self.window != nil) {
        if (occluded) {
            self.launcherWindowAlphaBeforeSwitcher = self.window.alpha;
            self.window.alpha = 0.0;
        } else {
            self.window.alpha = self.launcherWindowAlphaBeforeSwitcher;
        }
    }
    [self reconcileLauncherWindowLevelForReason:occluded
        ? @"switcher-visual-occlusion-applied"
        : @"switcher-visual-occlusion-cleared"];
    [self reconcileVisualWindowVisibilityForReason:
        @"launcher-blocking-state-changed"];
    [self updateMorePanelDismissInput];
    [self emitInteractionEvent:@"launcher-switcher-visual-occlusion"
                       details:@{
        @"occluded": @(occluded),
        @"reason": reason ?: @"",
        @"windowAlpha": self.window == nil ? @(-1.0) :
            @(self.window.alpha),
        @"windowInteractionEnabled": @(
            self.window != nil && self.window.userInteractionEnabled),
        @"morePanelStatePreserved": @YES,
        @"fanStatePreserved": @YES,
        @"madeKeyWindow": @NO
    }];
}

#pragma mark - Landscape panda orb

- (void)synchronizeLandscapeRailCatalog {
    if (self.landscapeRailScrollView == nil) return;
    NSArray<NSString *> *identifiers = [[self quickItemIdentifiers] arrayByAddingObject:MFLauncherMoreItemIdentifier];
    if (![identifiers isEqualToArray:self.landscapeRailItemIdentifiers])
        [self rebuildLandscapeRailButtons];
}

- (void)rebuildLandscapeRailButtons {
    self.landscapeRailHitContractSignature = @"";
    for (UIButton *button in self.landscapeRailButtons ?: @[]) {
        [button removeFromSuperview];
    }
    if (self.landscapeRailScrollView == nil) {
        self.landscapeRailButtons = @[];
        return;
    }
    NSMutableArray<NSString *> *identifiers = [NSMutableArray array];
    NSArray<NSString *> *quickItems = [self quickItemIdentifiers];
    NSUInteger quickCount = quickItems.count;
    if (quickCount > 0) {
        [identifiers addObjectsFromArray:[quickItems subarrayWithRange:
            NSMakeRange(0, quickCount)]];
    }
    [identifiers addObject:MFLauncherMoreItemIdentifier];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    CGFloat pitch = MFSmallWindowVerticalSlotPitch(
        CGRectGetWidth(self.landscapeRailScrollView.bounds),
        CGRectGetHeight(self.landscapeRailScrollView.bounds));
    if (pitch <= 0.0) pitch = 48.0;
    CGFloat iconSize = MFLauncherAppIconSize;
    [identifiers enumerateObjectsUsingBlock:^(
        NSString *identifier,
        NSUInteger index,
        __unused BOOL *stop
    ) {
        UIButton *button = [identifier isEqualToString:
            MFLauncherMoreItemIdentifier]
            ? [self moreButtonWithSize:iconSize]
            : [self quickItemButtonForIdentifier:identifier
                                            size:iconSize];
        button.frame = CGRectMake(
            (52.0 - iconSize) * 0.5,
            pitch * (CGFloat)index +
                (pitch - iconSize) * 0.5,
            iconSize,
            iconSize);
        [button addTarget:self
                   action:@selector(landscapeRailButtonTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        [self.landscapeRailScrollView addSubview:button];
        [buttons addObject:button];
    }];
    self.landscapeRailButtons = [buttons copy];
    self.landscapeRailItemIdentifiers = [identifiers copy];
    self.landscapeRailScrollView.contentSize = CGSizeMake(
        MFLauncherAppIconSize,
        MAX(CGRectGetHeight(self.landscapeRailScrollView.bounds),
            pitch * (CGFloat)buttons.count));
}

- (void)ensureLandscapeRail {
    if (self.landscapeRailView != nil || self.rootView == nil) {
        return;
    }
    UIView *rail = [UIView new];
    rail.backgroundColor = UIColor.clearColor;
    rail.layer.cornerRadius = 20.0;
    rail.layer.cornerCurve = kCACornerCurveContinuous;
    rail.clipsToBounds = YES;
    rail.hidden = YES;
    UIScrollView *scroll = [UIScrollView new];
    scroll.showsVerticalScrollIndicator = NO;
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.alwaysBounceVertical = NO;
    // App icons are controls first and scrolling targets only after movement.
    // UIScrollView may still cancel the control when a real vertical pan wins.
    scroll.delaysContentTouches = NO;
    scroll.canCancelContentTouches = YES;
    scroll.directionalLockEnabled = YES;
    scroll.decelerationRate = UIScrollViewDecelerationRateFast;
    scroll.contentInsetAdjustmentBehavior =
        UIScrollViewContentInsetAdjustmentNever;
    [rail addSubview:scroll];
    [self.rootView addSubview:rail];
    self.landscapeRailView = rail;
    self.landscapeRailScrollView = scroll;
    [self rebuildLandscapeRailButtons];
}

- (void)layoutLandscapeRail {
    if (!self.landscapeMode || !self.pandaGeometryResolved) {
        self.landscapeRailView.hidden = YES;
        self.landscapeRailVisible = NO;
        return;
    }
    [self ensureLandscapeRail];
    // Preferences may have changed while the Panda was collapsed and no rail
    // was visible. Refresh before its size and first visible frame are committed.
    [self synchronizeLandscapeRailCatalog];
    MFSmallWindowLandscapeWorkspaceGeometry geometry =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){
                self.pandaDisplayBounds.origin.x,
                self.pandaDisplayBounds.origin.y,
                self.pandaDisplayBounds.size.width,
                self.pandaDisplayBounds.size.height
            },
            (MFSmallWindowGeometrySize){393.0, 852.0});
    if (!geometry.valid) {
        self.landscapeRailView.hidden = YES;
        self.landscapeRailVisible = NO;
        return;
    }
    MFSmallWindowGeometryRect frame = geometry.launcherRailFrame;
    // The expanded Panda occupies the header; the scroll viewport starts below.
    frame.y += 66.0;
    frame.height = MAX(1.0,frame.height-66.0);
    CGFloat pitch = MFSmallWindowVerticalSlotPitch(frame.width,frame.height);
    CGFloat visibleHeight = MIN(frame.height,pitch*self.landscapeRailButtons.count);
    UIScreen *screen = self.window.windowScene.screen ?: UIScreen.mainScreen;
    CGPoint physicalCenter = CGPointMake(
        frame.x + frame.width * 0.5,
        frame.y + visibleHeight * 0.5);
    self.landscapeRailView.transform = CGAffineTransformIdentity;
    self.landscapeRailView.bounds = CGRectMake(
        0.0, 0.0, frame.width, visibleHeight);
    self.landscapeRailView.center = [self.rootView
        convertPoint:physicalCenter
        fromCoordinateSpace:screen.coordinateSpace];
    self.landscapeRailScrollView.frame = self.landscapeRailView.bounds;
    CGAffineTransform displayTransform = CGAffineTransformIdentity;
    NSDictionary<NSString *, id> *mappingDetails = nil;
    if (!MFSmallWindowResolveDisplayTransformForView(
            self.rootView,
            screen,
            &displayTransform,
            &mappingDetails)) {
        self.landscapeRailView.hidden = YES;
        self.landscapeRailView.userInteractionEnabled = NO;
        self.landscapeRailVisible = NO;
        self.pandaGeometryResolved = NO;
        self.pandaGeometryDetails = mappingDetails ?: @{};
        return;
    }
    self.landscapeRailView.transform = displayTransform;
    if (self.landscapeRailButtons.count == 0) [self rebuildLandscapeRailButtons];
    CGFloat iconSize = MIN(MFLauncherAppIconSize, frame.width);
    [self.landscapeRailButtons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, __unused BOOL *stop) {
        button.frame = CGRectMake((frame.width-iconSize)*0.5,
            pitch*index+(pitch-iconSize)*0.5,iconSize,iconSize);
    }];
    CGFloat contentHeight = MAX(visibleHeight,pitch*self.landscapeRailButtons.count);
    self.landscapeRailScrollView.contentSize = CGSizeMake(frame.width,contentHeight);
    self.landscapeRailScrollView.scrollEnabled = contentHeight > visibleHeight;
    self.landscapeRailScrollView.alwaysBounceVertical = contentHeight > visibleHeight;
    CGPoint offset = self.landscapeRailScrollView.contentOffset;
    self.landscapeRailScrollView.contentOffset = CGPointMake(0.0,
        MIN(MAX(0.0,offset.y),MAX(0.0,contentHeight-visibleHeight)));
    BOOL visible = self.landscapeRailRequestedVisible &&
        !self.landscapeQuickSessionDockVisible &&
        !self.hiddenForActiveWindow &&
        !self.systemSwitcherVisuallyOccluded;
    self.landscapeRailView.hidden = !visible;
    self.landscapeRailView.userInteractionEnabled = visible;
    self.landscapeRailVisible = visible;
}

- (void)emitLandscapeRailHitContractForReason:(NSString *)reason {
    if (!self.landscapeRailVisible || self.window == nil ||
        self.rootView == nil || self.landscapeRailView == nil ||
        self.landscapeRailScrollView == nil) {
        return;
    }
    UIScreen *screen = self.window.windowScene.screen ?: UIScreen.mainScreen;
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    [self.landscapeRailButtons enumerateObjectsUsingBlock:^(
        UIButton *button,
        NSUInteger index,
        __unused BOOL *stop
    ) {
        CGPoint localCenter = CGPointMake(CGRectGetMidX(button.bounds),
                                          CGRectGetMidY(button.bounds));
        CGPoint rootPoint = [button convertPoint:localCenter
                                           toView:self.rootView];
        CGPoint windowPoint = [self.rootView convertPoint:rootPoint
                                                   toView:self.window];
        CGPoint displayPoint = [self.rootView convertPoint:rootPoint
                                         toCoordinateSpace:
            screen.coordinateSpace];
        UIView *hitView = [self.window hitTest:windowPoint withEvent:nil];
        BOOL matches = hitView == button ||
            [hitView isDescendantOfView:button];
        [entries addObject:[NSString stringWithFormat:
            @"%lu:%@:frame=%@:root=%@:window=%@:display=%@:hit=%@:match=%d",
            (unsigned long)index,
            button.accessibilityIdentifier ?: @"",
            NSStringFromCGRect(button.frame),
            NSStringFromCGPoint(rootPoint),
            NSStringFromCGPoint(windowPoint),
            NSStringFromCGPoint(displayPoint),
            hitView == nil ? @"nil" : NSStringFromClass(hitView.class),
            matches]];
    }];
    NSString *signature = [NSString stringWithFormat:
        @"railFrame=%@;railBounds=%@;railTransform=%@;scrollFrame=%@;contentOffset=%@;contentSize=%@;items=%@",
        NSStringFromCGRect(self.landscapeRailView.frame),
        NSStringFromCGRect(self.landscapeRailView.bounds),
        NSStringFromCGAffineTransform(self.landscapeRailView.transform),
        NSStringFromCGRect(self.landscapeRailScrollView.frame),
        NSStringFromCGPoint(self.landscapeRailScrollView.contentOffset),
        NSStringFromCGSize(self.landscapeRailScrollView.contentSize),
        [entries componentsJoinedByString:@"|"]];
    if ([signature isEqualToString:self.landscapeRailHitContractSignature]) {
        return;
    }
    self.landscapeRailHitContractSignature = signature;
    NSLog(@"[MeiFlow] launcher evidence stage=landscape-rail-hit-contract-v121 reason=%@ orientation=%ld %@ businessMutation=0",
          reason ?: @"unknown",
          (long)self.resolvedDisplayOrientation,
          signature);
}

- (BOOL)appSelectionExpanded { return self.pandaOrbRevealed && self.landscapeRailRequestedVisible; }

- (void)updatePandaSelectionState:(BOOL)visible {
    BOOL changed=self.pandaOrbRevealed!=visible || self.landscapeRailRequestedVisible!=visible;
    self.pandaSelectionGeneration += 1;
    self.pandaOrbRevealed=visible;
    self.landscapeRailRequestedVisible=visible;
    if (changed && self.appSelectionExpansionHandler) self.appSelectionExpansionHandler(visible);
}

- (void)setLandscapeRailRequestedVisible:(BOOL)visible
                                animated:(BOOL)animated
                                  reason:(NSString *)reason {
    [self updatePandaSelectionState:visible];
    void (^layout)(void)=^{ [self layoutLauncherViews]; };
    if (animated) [UIView animateWithDuration:0.18 delay:0
        options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionCurveEaseOut animations:layout completion:nil];
    else layout();
    [self reconcileLauncherWindowLevelForReason:reason];
    [self reconcileVisualWindowVisibilityForReason:reason];
    NSLog(@"[MeiFlow] launcher panda stage=selection-state-v293 expanded=%d railVisible=%d pandaHidden=%d windowHidden=%d generation=%lu reason=%@",
        self.appSelectionExpanded,self.landscapeRailVisible,self.pandaOrbButton.hidden,self.window.hidden,
        (unsigned long)self.pandaSelectionGeneration,reason ?: @"");
    [self emitInteractionEvent:@"landscape-app-rail-visibility" details:@{
        @"requestedVisible":@(visible),@"visible":@(self.landscapeRailVisible),
        @"quickSessionDockVisible":@(self.landscapeQuickSessionDockVisible),
        @"itemCount":@(self.landscapeRailButtons.count),@"reason":reason ?: @""}];
}

- (void)landscapeRailButtonTapped:(UIButton *)button {
    NSString *identifier = button.accessibilityIdentifier ?: @"";
    NSUInteger index = [self.landscapeRailButtons
        indexOfObjectIdenticalTo:button];
    CGPoint localCenter = CGPointMake(CGRectGetMidX(button.bounds),
                                      CGRectGetMidY(button.bounds));
    CGPoint rootPoint = self.rootView == nil ? CGPointZero :
        [button convertPoint:localCenter toView:self.rootView];
    UIScreen *screen = self.window.windowScene.screen ?: UIScreen.mainScreen;
    CGPoint displayPoint = self.rootView == nil ? CGPointZero :
        [self.rootView convertPoint:rootPoint
                 toCoordinateSpace:screen.coordinateSpace];
    NSLog(@"[MeiFlow] launcher evidence stage=landscape-rail-tap-v121 identifier=%@ index=%ld buttonFrame=%@ rootPoint=%@ displayPoint=%@ contentOffset=%@ businessMutation=0",
          identifier,
          index == NSNotFound ? -1L : (long)index,
          NSStringFromCGRect(button.frame),
          NSStringFromCGPoint(rootPoint),
          NSStringFromCGPoint(displayPoint),
          NSStringFromCGPoint(self.landscapeRailScrollView.contentOffset));
    if (identifier.length == 0 || index == NSNotFound ||
        button.superview != self.landscapeRailScrollView) return;
    if (![identifier isEqualToString:MFLauncherMoreItemIdentifier] &&
        ![[self quickItemIdentifiers] containsObject:identifier]) return;
    if ([identifier isEqualToString:MFLauncherMoreItemIdentifier]) {
        [self setLandscapeRailRequestedVisible:NO
                                      animated:YES
                                        reason:@"ellipsis-selected"];
        [self showAppPanelForSource:MFSmallWindowRequestSourceFloatingOrb
                  preferredMiniSide:MFSmallWindowLauncherMiniAnchorSideRight
                    anchorSideValid:NO];
        return;
    }
    [self setLandscapeRailRequestedVisible:NO animated:YES reason:@"app-selected"];
    [self commitQuickItemIdentifier:identifier
                             source:MFSmallWindowRequestSourceFloatingOrb
                  preferredMiniSide:MFSmallWindowLauncherMiniAnchorSideRight
                    anchorSideValid:NO];
}

- (void)setLandscapeQuickSessionDockVisible:(BOOL)visible {
    if (_landscapeQuickSessionDockVisible == visible) {
        return;
    }
    _landscapeQuickSessionDockVisible = visible;
    [self layoutLandscapeRail];
    [self reconcileLauncherWindowLevelForReason:visible
        ? @"landscape-quick-dock-replaced-app-rail"
        : @"landscape-app-rail-restored-after-quick-dock"];
    [self reconcileVisualWindowVisibilityForReason:
        @"landscape-visual-state-changed"];
}

- (void)setPandaOrbRevealed:(BOOL)revealed animated:(BOOL)animated reason:(NSString *)reason {
    [self setLandscapeRailRequestedVisible:revealed animated:animated reason:reason];
}

- (void)handlePandaOrbPan:(UIPanGestureRecognizer *)gesture {
    if (!self.orientationRouteResolved || !self.landscapeMode || !self.pandaGeometryResolved ||
        [self isSpringBoardLocked]) return;
    if (gesture.state==UIGestureRecognizerStateBegan) {
        self.pandaSelectionGeneration += 1;
        self.pandaPanStartedExpanded=self.appSelectionExpanded;
        self.pandaOrbDragStartCenter=self.pandaOrbButton.center;
        return;
    }
    CGPoint translation=[gesture translationInView:self.rootView];
    UIScreen *screen=self.window.windowScene.screen ?: UIScreen.mainScreen;
    CGPoint start=[self.rootView convertPoint:self.pandaOrbDragStartCenter toCoordinateSpace:screen.coordinateSpace];
    CGPoint moved=[self.rootView convertPoint:CGPointMake(self.pandaOrbDragStartCenter.x+translation.x,
        self.pandaOrbDragStartCenter.y+translation.y) toCoordinateSpace:screen.coordinateSpace];
    CGFloat dx=moved.x-start.x,dy=moved.y-start.y;
    if (gesture.state==UIGestureRecognizerStateChanged || gesture.state==UIGestureRecognizerStateEnded) {
        BOOL expanded=MFLauncherPandaExpansionForTranslation(self.appSelectionExpanded,dx,dy);
        if (expanded!=self.appSelectionExpanded) [self setLandscapeRailRequestedVisible:expanded animated:YES reason:@"panda-inward-or-outward-swipe"];
    } else if (gesture.state==UIGestureRecognizerStateCancelled) {
        [self setLandscapeRailRequestedVisible:self.pandaPanStartedExpanded animated:YES reason:@"panda-swipe-cancelled"];
    }
}

- (void)retryPandaGeometryForGeneration:(NSUInteger)generation attempt:(NSUInteger)attempt {
    if (attempt>=8 || [self isSpringBoardLocked]) return;
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.15*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        __strong typeof(weakSelf) self=weakSelf;
        if (!self || self.orientationRefreshGeneration!=generation || !self.landscapeMode || self.pandaGeometryResolved) return;
        [self.window layoutIfNeeded];
        [self layoutLauncherViews];
        [self reloadPreferences];
        [self reconcileLauncherWindowLevelForReason:@"panda-geometry-retry"];
        NSLog(@"[MeiFlow] launcher panda stage=geometry-retry-v293 attempt=%lu orientation=%ld physical=%@ rootAttached=%d geometryResolved=%d pandaHidden=%d windowHidden=%d",
            (unsigned long)attempt,(long)self.resolvedDisplayOrientation,
            NSStringFromCGRect(UIScreen.mainScreen.coordinateSpace.bounds),self.rootView.window==self.window,
            self.pandaGeometryResolved,self.pandaOrbButton.hidden,self.window.hidden);
        if (!self.pandaGeometryResolved) [self retryPandaGeometryForGeneration:generation attempt:attempt+1];
    });
}

- (void)ensurePandaOutsideObserverInstalled {
    if (self.pandaOutsideObserverRegistered) return;
    if (!self.pandaOutsideObserver) self.pandaOutsideObserver=[MFLauncherOutsideTouchObserver new];
    __weak typeof(self) weakSelf=self;
    self.pandaOutsideObserver.touchDownHandler=^(UITouch *touch){
        __strong typeof(weakSelf) self=weakSelf;
        if (!self.appSelectionExpanded || !self.landscapeMode || self.window.hidden ||
            self.systemSwitcherVisuallyOccluded || self.morePanelController.isVisible || [self isSpringBoardLocked]) return;
        CGPoint windowPoint=CGPointZero;
        MFLauncherPandaTouchRegion region=MFLauncherClassifyPandaTouch(touch,self.window,
            @[self.pandaOrbButton,self.landscapeRailView],&windowPoint);
        NSLog(@"[MeiFlow] launcher panda stage=touch-region-v294 region=%lu touchWindow=%@ hitView=%@ point=%@ generation=%lu",
            (unsigned long)region,NSStringFromClass(touch.window.class),NSStringFromClass(touch.view.class),
            NSStringFromCGPoint(windowPoint),(unsigned long)self.pandaSelectionGeneration);
        if (region!=MFLauncherPandaTouchOutside) return;
        NSUInteger generation=self.pandaSelectionGeneration;
        dispatch_async(dispatch_get_main_queue(),^{
            if (self.pandaSelectionGeneration==generation && self.appSelectionExpanded)
                [self setLandscapeRailRequestedVisible:NO animated:YES reason:@"outside-touch"];
        });
    };
    NSDictionary *details=nil;
    self.pandaOutsideObserverRegistered=MFRegisterSystemGlobalGestureRecognizer(self.pandaOutsideObserver,&details);
    NSLog(@"[MeiFlow] launcher panda stage=outside-observer-v293 registered=%d touchCancelled=0",self.pandaOutsideObserverRegistered);
}

- (void)updateMorePanelDismissInput {
    MFSystemMorePanelDismissGestureRecognizer *recognizer=[MFSystemMorePanelDismissGestureRecognizer sharedRecognizer];
    if (!self.morePanelController.isAcceptingInput || self.systemSwitcherVisuallyOccluded || self.window.hidden || [self isSpringBoardLocked]) {
        if (self.moreDismissIdentity.length) [recognizer withdrawTargetIdentity:self.moreDismissIdentity generation:self.moreDismissGeneration];
        self.moreDismissIdentity=nil;return;
    }
    if (![recognizer ensureSystemRegistrationWithDetails:NULL]) return;
    NSString *identity=[NSString stringWithFormat:@"more-panel:%p",self.morePanelController];
    NSUInteger generation=self.morePanelController.visibilityGeneration;
    __weak typeof(self) weakSelf=self;
    BOOL published=[recognizer publishTargetIdentity:identity generation:generation targetProvider:^MFSystemMiniGestureTarget *{
        __strong typeof(weakSelf) self=weakSelf;
        if (!self || !self.morePanelController.isAcceptingInput || self.morePanelController.visibilityGeneration!=generation ||
            self.systemSwitcherVisuallyOccluded || self.window.hidden) return nil;
        CGRect display=self.window.screen.coordinateSpace.bounds;
        UIView *panel=self.morePanelController.panelView;
        CGRect rect=MFSmallWindowPhysicalRectForView(panel,panel.bounds);
        if (CGRectIsEmpty(rect)) return nil;
        MFSystemMiniGestureTarget *target=[[MFSystemMiniGestureTarget alloc] initWithIdentity:identity generation:generation
            visualFrame:display displayBounds:display anchoredLeft:NO anchoredAtTop:NO];
        target.excludedRects=@[[NSValue valueWithCGRect:rect]];return target;
    } interactionHandler:^(MFSystemMiniGestureRecognizer *gesture){
        __strong typeof(weakSelf) self=weakSelf;
        if (gesture.state==UIGestureRecognizerStateEnded && self.morePanelController.isAcceptingInput &&
            self.morePanelController.visibilityGeneration==generation) {
            NSLog(@"[MeiFlow] launcher more stage=outside-dismiss-v295 consumed=1 generation=%lu",(unsigned long)generation);
            [self.morePanelController dismissAnimated:YES];
        }
    }];
    if (published) {self.moreDismissIdentity=identity;self.moreDismissGeneration=generation;}
}

#pragma mark - Flyme More panel

- (void)showAppPanelForSource:(MFSmallWindowRequestSource)source
            preferredMiniSide:
                (MFSmallWindowLauncherMiniAnchorSide)anchorSide
              anchorSideValid:(BOOL)anchorSideValid {
    if (self.hiddenForActiveWindow || self.systemSwitcherVisuallyOccluded ||
        [self isSpringBoardLocked] ||
        self.morePanelController == nil) {
        return;
    }
    [self hideFanMenuAnimated:NO];
    self.appPanelLaunchSource = source;
    self.appPanelAnchorSide = anchorSide;
    self.appPanelAnchorSideValid = anchorSideValid;
    [self layoutMorePanelForCurrentOrientation];
    [self.morePanelController showAnimated:YES];
    [self emitInteractionEvent:@"flyme-more-panel-opened"
                       details:@{
        @"source": MFSmallWindowRequestSourceName(source),
        @"preferredMiniSide": anchorSide ==
            MFSmallWindowLauncherMiniAnchorSideLeft ? @"left" : @"right",
        @"anchorSideValid": @(anchorSideValid),
        @"catalog": [self.morePanelController diagnosticSnapshot]
    }];
}

- (void)dismissAppPanelAnimated:(BOOL)animated {
    [self.morePanelController dismissAnimated:animated];
}

- (void)handleMorePanelSelection:(NSString *)quickItemIdentifier {
    if (quickItemIdentifier.length == 0 || !self.morePanelController.isAcceptingInput ||
        self.hiddenForActiveWindow || self.systemSwitcherVisuallyOccluded ||
        [self isSpringBoardLocked]) {
        return;
    }
    MFSmallWindowRequestSource source = self.appPanelLaunchSource;
    MFSmallWindowLauncherMiniAnchorSide anchorSide = self.appPanelAnchorSide;
    BOOL anchorSideValid = self.appPanelAnchorSideValid;
    [self.morePanelController dismissAnimated:YES];
    [self commitQuickItemIdentifier:quickItemIdentifier
                             source:source
                  preferredMiniSide:anchorSide
                    anchorSideValid:anchorSideValid];
}

- (void)commitQuickItemIdentifier:(NSString *)quickItemIdentifier
                            source:(MFSmallWindowRequestSource)source
                 preferredMiniSide:
                     (MFSmallWindowLauncherMiniAnchorSide)anchorSide
                   anchorSideValid:(BOOL)anchorSideValid {
    NSString *bundleIdentifier =
        MFSmallWindowBundleIdentifierFromQuickItemIdentifier(
            quickItemIdentifier);
    if (bundleIdentifier.length > 0) {
        [self commitLaunchBundleIdentifier:bundleIdentifier
                                    source:source
                         preferredMiniSide:anchorSide
                           anchorSideValid:anchorSideValid];
        return;
    }
    NSString *functionIdentifier =
        MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(
            quickItemIdentifier);
    [self commitFunctionIdentifier:functionIdentifier ?: @""
                             source:source];
}

- (void)commitFunctionIdentifier:(NSString *)functionIdentifier
                           source:(MFSmallWindowRequestSource)source {
    if (functionIdentifier.length == 0 ||
        self.inputSuppressedForTransition ||
        self.hiddenForActiveWindow || self.systemSwitcherVisuallyOccluded ||
        [self isSpringBoardLocked]) {
        return;
    }
    MFSmallWindowFunctionSpec *spec =
        MFSmallWindowFunctionSpecForIdentifier(functionIdentifier);
    NSURL *URL = spec.URL;
    if (spec == nil || URL == nil) {
        [self emitInteractionEvent:@"launcher-function-unavailable"
                           details:@{
            @"functionIdentifier": functionIdentifier,
            @"source": MFSmallWindowRequestSourceName(source),
            @"reason": @"unknown-function"
        }];
        return;
    }
    // The router opens the App in a Lightweight window and hands it the URL
    // there (like an App-to-App open); without the router the system opens
    // it fullscreen as before.
    BOOL smallWindow = NO;
    if (spec.inAppShortcutNotificationName.length > 0) {
        // No URL reaches this page: the URL only opens the App; once it landed
        // in the window, ask the App to run its own quick action there.
        __weak typeof(self) weakSelf = self;
        smallWindow = [MFExternalApplicationDiagnostics
            expectFunctionOpenForTarget:spec.targetBundleIdentifier
                              delivered:^(BOOL accepted) {
            __strong typeof(weakSelf) self = weakSelf;
            [self emitInteractionEvent:@"launcher-function-shortcut-requested"
                               details:@{
                @"functionIdentifier": functionIdentifier,
                @"openDelivered": @(accepted)
            }];
            if (!accepted) return;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                MFSmallWindowFunctionPostInAppShortcutRequest(spec);
            });
        }];
    } else {
        smallWindow = [MFExternalApplicationDiagnostics
            expectFunctionOpenForTarget:spec.targetBundleIdentifier];
    }
    [self emitInteractionEvent:@"launcher-function-committed"
                       details:@{
        @"functionIdentifier": functionIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"executionBoundary": @"typed-function-open-url",
        @"targetBundleIdentifier": spec.targetBundleIdentifier,
        @"targetURLScheme": URL.scheme ?: @"",
        @"smallWindowExpected": @(smallWindow)
    }];
    __weak typeof(self) weakSelf = self;
    [UIApplication.sharedApplication openURL:URL
                                     options:@{}
                           completionHandler:^(BOOL accepted) {
        __strong typeof(weakSelf) self = weakSelf;
        [self emitInteractionEvent:@"launcher-function-open-url-completed"
                           details:@{
            @"functionIdentifier": functionIdentifier,
            @"acceptedBySystem": @(accepted),
            @"postcondition":
                @"accepted-does-not-prove-the-function-page-is-visible"
        }];
        if (!accepted) {
            UINotificationFeedbackGenerator *feedback =
                [UINotificationFeedbackGenerator new];
            [feedback notificationOccurred:
                UINotificationFeedbackTypeError];
        }
    }];
}

#pragma mark - Portrait corner fan

- (void)handleFullscreenShrinkGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    if(gesture!=self.fullscreenShrinkPan || !gesture.intentCommitted)return;
    if(self.fullscreenShrinkProgressHandler)self.fullscreenShrinkProgressHandler(gesture);
}

- (void)showFanMenuForLeftSide:(BOOL)left {
    [self hideFanMenuAnimated:NO];
    NSMutableArray<NSString *> *identifiers = [NSMutableArray arrayWithObject:
        MFLauncherMoreItemIdentifier];
    NSArray<NSString *> *quickItems = [self quickItemIdentifiers];
    [identifiers addObjectsFromArray:[quickItems subarrayWithRange:
        NSMakeRange(0,MIN((NSUInteger)5,quickItems.count))]];
    CGRect bounds = self.rootView.bounds;
    CGRect safeBounds = UIEdgeInsetsInsetRect(
        bounds, self.rootView.safeAreaInsets);
    if (CGRectIsEmpty(safeBounds)) {
        safeBounds = bounds;
    }
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    NSMutableArray<NSValue *> *hitFrames = [NSMutableArray array];
    [identifiers enumerateObjectsUsingBlock:^(
        NSString *identifier,
        NSUInteger index,
        __unused BOOL *stop
    ) {
        UIButton *button = [identifier isEqualToString:
            MFLauncherMoreItemIdentifier]
            ? [self moreButtonWithSize:MFLauncherAppIconSize]
            : [self quickItemButtonForIdentifier:identifier
                                            size:MFLauncherAppIconSize];
        MFSmallWindowLauncherItemLayout layout =
            MFSmallWindowLauncherItemLayoutForIndex(
            (MFSmallWindowInteractionRect){
                bounds.origin.x,
                bounds.origin.y,
                bounds.size.width,
                bounds.size.height
            },
            (MFSmallWindowInteractionRect){
                safeBounds.origin.x,
                safeBounds.origin.y,
                safeBounds.size.width,
                safeBounds.size.height
            },
            left,
            (unsigned long)index,
            (unsigned long)identifiers.count,
            MFLauncherAppIconSize,
            MFLauncherFanHitExpansion
        );
        CGRect visualFrame = CGRectMake(
            layout.visualFrame.x,
            layout.visualFrame.y,
            layout.visualFrame.width,
            layout.visualFrame.height
        );
        CGRect hitFrame = CGRectMake(
            layout.hitFrame.x,
            layout.hitFrame.y,
            layout.hitFrame.width,
            layout.hitFrame.height
        );
        button.frame = visualFrame;
        button.userInteractionEnabled = NO;
        button.alpha = 0.0;
        button.transform = CGAffineTransformMakeScale(0.58, 0.58);
        [self.rootView addSubview:button];
        [buttons addObject:button];
        [hitFrames addObject:[NSValue valueWithCGRect:hitFrame]];
        [self emitInteractionEvent:@"launcher-menu-item-layout"
                           details:@{
            @"side": left ? @"left" : @"right",
            @"itemIdentifier": identifier,
            @"itemIndex": @(index),
            @"layoutContract":
                @"physical-corner-reference-arc-fixed-inner-more-added-order-top-to-bottom",
            @"visualShape": @"circle",
            @"visualDiameter": @(MFLauncherAppIconSize),
            @"hitExpansion": @(MFLauncherFanHitExpansion),
            @"visualFrame": NSStringFromCGRect(visualFrame),
            @"hitFrame": NSStringFromCGRect(hitFrame)
        }];
    }];
    self.fanButtons = [buttons copy];
    self.fanHitFrames = [hitFrames copy];
    self.selectedFanButton = nil;
    self.fanMenuVisible = YES;
    MFSmallWindowLauncherFanDismissalState dismissal =
        self.fanDismissalState;
    MFSmallWindowLauncherFanDismissalInvalidate(&dismissal);
    self.fanDismissalState = dismissal;
    [self reconcileLauncherWindowLevelForReason:@"portrait-fan-opened"];
    [self reconcileVisualWindowVisibilityForReason:@"portrait-fan-opened"];
    [UIView animateWithDuration:0.16
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        for (UIButton *button in buttons) {
            button.alpha = 1.0;
            button.transform = CGAffineTransformIdentity;
        }
    } completion:nil];
}

- (UIButton *)fanButtonAtPoint:(CGPoint)point {
    UIButton *nearest = nil;
    CGFloat nearestDistanceSquared = CGFLOAT_MAX;
    NSUInteger count = MIN(self.fanButtons.count, self.fanHitFrames.count);
    for (NSUInteger index = 0; index < count; index += 1) {
        CGRect hitFrame = self.fanHitFrames[index].CGRectValue;
        if (!CGRectContainsPoint(hitFrame, point)) {
            continue;
        }
        UIButton *button = self.fanButtons[index];
        CGFloat deltaX = point.x - CGRectGetMidX(button.frame);
        CGFloat deltaY = point.y - CGRectGetMidY(button.frame);
        CGFloat distanceSquared = deltaX * deltaX + deltaY * deltaY;
        if (distanceSquared < nearestDistanceSquared) {
            nearest = button;
            nearestDistanceSquared = distanceSquared;
        }
    }
    return nearest;
}

- (CGRect)fanHitFrameForButton:(UIButton *)button {
    NSUInteger index = [self.fanButtons indexOfObjectIdenticalTo:button];
    if (index == NSNotFound || index >= self.fanHitFrames.count) {
        return CGRectZero;
    }
    return self.fanHitFrames[index].CGRectValue;
}

- (void)updateFanSelectionAtPoint:(CGPoint)point {
    UIButton *selection = [self fanButtonAtPoint:point];
    if (selection == self.selectedFanButton) {
        return;
    }
    NSString *previousIdentifier =
        self.selectedFanButton.accessibilityIdentifier ?: @"";
    self.selectedFanButton.transform = CGAffineTransformIdentity;
    self.selectedFanButton = selection;
    selection.transform = CGAffineTransformMakeScale(1.14, 1.14);
    if (selection != nil) {
        UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc]
            initWithStyle:UIImpactFeedbackStyleLight];
        [feedback impactOccurred];
    }
    [self emitInteractionEvent:@"launcher-menu-selection-changed"
                       details:@{
        @"previousIdentifier": previousIdentifier,
        @"selectedIdentifier":
            selection.accessibilityIdentifier ?: @"",
        @"point": NSStringFromCGPoint(point),
        @"visualFrame": selection == nil ? @"" :
            NSStringFromCGRect(selection.frame),
        @"hitFrame": selection == nil ? @"" :
            NSStringFromCGRect([self fanHitFrameForButton:selection])
    }];
}

- (void)handleCornerPan:(MFSystemCornerPanGestureRecognizer *)gesture {
    if (gesture != self.globalCornerPan ||
        gesture.invalidatedByWatchdog ||
        gesture.latchedSide == MFSystemCornerPanSideNone ||
        !self.orientationRouteResolved || self.landscapeMode) {
        if (self.fanMenuVisible) {
            NSString *reason = gesture.invalidatedByWatchdog
                ? @"recognizer-watchdog"
                : (!self.orientationRouteResolved
                    ? @"orientation-route-unresolved"
                    : (self.landscapeMode
                    ? @"orientation-route-changed"
                    : @"recognizer-route-invalid"));
            [self emitInteractionEvent:@"corner-gesture-cancelled"
                               details:@{
                @"reason": reason,
                @"state": @(gesture.state),
                @"location": NSStringFromCGPoint(gesture.displayPoint)
            }];
        }
        [self hideFanMenuAnimated:NO];
        return;
    }
    BOOL left = gesture.latchedSide == MFSystemCornerPanSideLeft;
    CGPoint location = gesture.displayPoint;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self showFanMenuForLeftSide:left];
        [self updateFanSelectionAtPoint:location];
        [self emitInteractionEvent:@"global-corner-gesture-began"
                           details:@{
            @"scope": @"system-global",
            @"side": left ? @"left" : @"right",
            @"location": NSStringFromCGPoint(location),
            @"itemCount": @(self.fanButtons.count),
            @"recognizer": [gesture diagnosticSnapshot]
        }];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        [self updateFanSelectionAtPoint:location];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    UIButton *finalButton = gesture.state == UIGestureRecognizerStateEnded
        ? [self fanButtonAtPoint:location] : nil;
    NSString *identifier = finalButton.accessibilityIdentifier;
    BOOL commit = identifier.length > 0;
    NSString *cancelReason = commit ? @"" :
        (gesture.state == UIGestureRecognizerStateCancelled
            ? @"recognizer-cancelled" : @"release-outside-item-hit-frame");
    [self emitInteractionEvent:@"corner-gesture-finished"
                       details:@{
        @"scope": @"system-global",
        @"side": left ? @"left" : @"right",
        @"state": @(gesture.state),
        @"committed": @(commit),
        @"selectedIdentifier": identifier ?: @"",
        @"selectedVisualFrame": finalButton == nil ? @"" :
            NSStringFromCGRect(finalButton.frame),
        @"selectedHitFrame": finalButton == nil ? @"" :
            NSStringFromCGRect([self fanHitFrameForButton:finalButton]),
        @"cancelReason": cancelReason,
        @"translation": NSStringFromCGPoint(gesture.displayTranslation),
        @"recognizer": [gesture diagnosticSnapshot]
    }];
    if (!commit) {
        [self emitInteractionEvent:@"corner-gesture-cancelled"
                           details:@{
            @"reason": cancelReason,
            @"side": left ? @"left" : @"right",
            @"location": NSStringFromCGPoint(location),
            @"translation": NSStringFromCGPoint(gesture.displayTranslation)
        }];
    }
    [self hideFanMenuAnimated:YES];
    if ([identifier isEqualToString:MFLauncherMoreItemIdentifier]) {
        [self showAppPanelForSource:MFSmallWindowRequestSourceEdgeGesture
                  preferredMiniSide:(left ?
                    MFSmallWindowLauncherMiniAnchorSideLeft :
                    MFSmallWindowLauncherMiniAnchorSideRight)
                    anchorSideValid:YES];
    } else if (commit) {
        [self commitQuickItemIdentifier:identifier
                                 source:MFSmallWindowRequestSourceEdgeGesture
                      preferredMiniSide:(left ?
                        MFSmallWindowLauncherMiniAnchorSideLeft :
                        MFSmallWindowLauncherMiniAnchorSideRight)
                        anchorSideValid:YES];
    }
}

- (void)hideFanMenuAnimated:(BOOL)animated {
    NSArray<UIButton *> *buttons = self.fanButtons;
    self.fanButtons = @[];
    self.fanHitFrames = @[];
    self.selectedFanButton = nil;
    self.fanMenuVisible = NO;
    MFSmallWindowLauncherFanDismissalState dismissal =
        self.fanDismissalState;
    NSUInteger dismissalGeneration = MFSmallWindowLauncherFanDismissalBegin(
        &dismissal, buttons.count > 0, animated);
    self.fanDismissalState = dismissal;
    BOOL holdsVisual = MFSmallWindowLauncherFanDismissalIsInFlight(dismissal);
    [self reconcileLauncherWindowLevelForReason:holdsVisual
        ? @"portrait-fan-dismissal-began" : @"portrait-fan-hidden"];
    [self reconcileVisualWindowVisibilityForReason:holdsVisual
        ? @"portrait-fan-dismissal-began" : @"portrait-fan-hidden"];
    if (buttons.count == 0) {
        return;
    }
    void (^changes)(void) = ^{
        for (UIButton *button in buttons) {
            button.alpha = 0.0;
            button.transform = CGAffineTransformMakeScale(0.68, 0.68);
        }
    };
    void (^finish)(BOOL) = ^(__unused BOOL completed) {
        for (UIButton *button in buttons) {
            [button removeFromSuperview];
        }
        MFSmallWindowLauncherFanDismissalState completionDismissal =
            self.fanDismissalState;
        if (MFSmallWindowLauncherFanDismissalComplete(
                &completionDismissal, dismissalGeneration)) {
            self.fanDismissalState = completionDismissal;
            [self reconcileVisualWindowVisibilityForReason:
                @"portrait-fan-dismissal-completed"];
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.14
                         animations:changes
                         completion:finish];
    } else {
        changes();
        finish(YES);
    }
}

- (void)commitLaunchBundleIdentifier:(NSString *)bundleIdentifier
                               source:(MFSmallWindowRequestSource)source {
    [self commitLaunchBundleIdentifier:bundleIdentifier
                                source:source
                     preferredMiniSide:MFSmallWindowLauncherMiniAnchorSideRight
                       anchorSideValid:NO];
}

- (void)commitLaunchBundleIdentifier:(NSString *)bundleIdentifier
                               source:(MFSmallWindowRequestSource)source
                    preferredMiniSide:
                        (MFSmallWindowLauncherMiniAnchorSide)anchorSide
                      anchorSideValid:(BOOL)anchorSideValid {
    if (bundleIdentifier.length == 0 ||
        self.hiddenForActiveWindow || [self isSpringBoardLocked]) {
        return;
    }
    [self emitInteractionEvent:@"launcher-app-committed"
                       details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"preferredMiniSide": anchorSide ==
            MFSmallWindowLauncherMiniAnchorSideLeft ? @"left" : @"right",
        @"anchorSideValid": @(anchorSideValid)
    }];
    if (self.launchHandler != nil) {
        self.launchHandler(bundleIdentifier, source, anchorSide,
                           anchorSideValid);
    }
}

@end
