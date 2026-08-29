#import "MFStartupPlaceholderController.h"

#include <math.h>

#import "MFPassThroughWindow.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"
#import "MFSmallWindowShellPresenter.h"
#import "MFStartupPlaceholderProvider.h"

static CGFloat const MFStartupPlaceholderAlignmentTolerance = 1.0;

static MFSmallWindowGeometryRect MFPlaceholderGeometryRectFromCGRect(
    CGRect rect
) {
    return (MFSmallWindowGeometryRect){
        rect.origin.x, rect.origin.y, rect.size.width, rect.size.height
    };
}

static CGRect MFPlaceholderCGRectFromGeometryRect(
    MFSmallWindowGeometryRect rect
) {
    return CGRectMake(rect.x, rect.y, rect.width, rect.height);
}

static MFSmallWindowPresentationGeometry MFPlaceholderPresentationGeometry(
    NSString *bundleIdentifier,
    CGRect sceneBounds,
    UIEdgeInsets safeInsets,
    CGSize nativeHostSize
) {
    CGRect safeBounds = CGRectGetWidth(sceneBounds) >
            CGRectGetHeight(sceneBounds)
        ? sceneBounds : UIEdgeInsetsInsetRect(sceneBounds, safeInsets);
    BOOL usesPortraitLandscapeMiniProfile =
        CGRectGetWidth(sceneBounds) < CGRectGetHeight(sceneBounds) &&
        nativeHostSize.width > nativeHostSize.height;
    NSString *miniCenterYComponent = usesPortraitLandscapeMiniProfile
        ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    return MFSmallWindowCalculatePresentationGeometry(
        MFPlaceholderGeometryRectFromCGRect(sceneBounds),
        MFPlaceholderGeometryRectFromCGRect(safeBounds),
        (MFSmallWindowGeometrySize){
            nativeHostSize.width, nativeHostSize.height},
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", bundleIdentifier, 1.0),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", bundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", bundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            miniCenterYComponent, bundleIdentifier, -1.0)
    );
}

static NSDictionary<NSString *, id> *MFPlaceholderGeometryMetadata(
    MFSmallWindowPresentationGeometry presentation,
    MFSmallWindowStartupRoleGeometry geometry,
    CGSize nativeHostSize,
    NSString *phase
) {
    if (!presentation.valid || !geometry.valid) {
        return @{
            @"valid": @NO,
            @"phase": phase ?: @"",
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize)
        };
    }
    return @{
        @"valid": @YES,
        @"phase": phase ?: @"",
        @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
        @"role": @(geometry.role),
        @"roleName": geometry.role ==
                MFSmallWindowStartupRoleLightweight ? @"lightweight" :
            (geometry.role == MFSmallWindowStartupRoleMiniLeft ?
                @"mini-left" : @"mini-right"),
        @"displayLandscape": @(geometry.displayLandscape),
        @"targetLandscape": @(geometry.targetLandscape),
        @"scale": @(geometry.roleScale),
        @"contentCenter": NSStringFromCGPoint(CGPointMake(
            geometry.contentCenter.x, geometry.contentCenter.y)),
        @"contentSize": NSStringFromCGSize(CGSizeMake(
            geometry.contentSize.width, geometry.contentSize.height)),
        @"shellSize": NSStringFromCGSize(CGSizeMake(
            presentation.shellSize.width, presentation.shellSize.height)),
        @"shellVisualFrame": NSStringFromCGRect(
            MFPlaceholderCGRectFromGeometryRect(geometry.shellVisualFrame)),
        @"contentVisualFrame": NSStringFromCGRect(
            MFPlaceholderCGRectFromGeometryRect(geometry.contentVisualFrame)),
        @"geometryStorageScope": @"global"
    };
}

static CGSize MFPlaceholderEstimatedNativeSize(
    NSString *bundleIdentifier,
    CGRect displayBounds,
    NSInteger currentOrientation,
    NSDictionary<NSString *, id> **orientationPolicyOut
) {
    NSDictionary<NSString *, id> *orientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentOrientation) ?: @{};
    if (orientationPolicyOut != NULL) {
        *orientationPolicyOut = orientationPolicy;
    }
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    CGSize result = displayBounds.size;
    if ([orientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved) {
        CGRect fixedBounds = UIScreen.mainScreen.fixedCoordinateSpace.bounds;
        MFSmallWindowOrientationSize oriented =
            MFSmallWindowOrientationSizeForAspect(
                (MFSmallWindowOrientationSize){
                    fixedBounds.size.width, fixedBounds.size.height},
                targetAspect);
        if (oriented.width > 0.0 && oriented.height > 0.0) {
            result = CGSizeMake(oriented.width, oriented.height);
        }
    }
    return result;
}

@interface MFStartupPlaceholderController ()
@property (nonatomic, strong, readwrite, nullable)
    MFPassThroughWindow *window;
@property (nonatomic, strong, readwrite, nullable) UIView *contentView;
@property (nonatomic, copy, readwrite) NSDictionary<NSString *, id> *metadata;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, strong) MFStartupPlaceholderProvider *provider;
@end

@implementation MFStartupPlaceholderController

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _provider = [MFStartupPlaceholderProvider new];
        _metadata = @{};
    }
    return self;
}

- (BOOL)showForBundleIdentifier:(NSString *)bundleIdentifier
                            role:(MFSmallWindowStartupRole)role {
    [self hideAnimated:NO];
    self.metadata = @{};
    if (bundleIdentifier.length == 0) {
        return NO;
    }

    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        self.metadata = @{
            @"available": @NO,
            @"reason": @"missing-main-window-scene"
        };
        return NO;
    }
    CGRect bounds = scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(bounds)) {
        self.metadata = @{
            @"available": @NO,
            @"reason": @"empty-main-window-scene-bounds"
        };
        return NO;
    }

    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&currentOrientation, NULL);
    NSDictionary<NSString *, id> *orientationPolicy = nil;
    CGSize estimatedNativeSize = MFPlaceholderEstimatedNativeSize(
        bundleIdentifier, bounds, currentOrientation, &orientationPolicy);

    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:scene];
    window.frame = bounds;
    window.backgroundColor = UIColor.clearColor;
    window.windowLevel = MFSmallWindowStartupRepresentationWindowLevel();
    UIViewController *rootController = [UIViewController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;

    MFSmallWindowPresentationGeometry presentation =
        MFPlaceholderPresentationGeometry(
            bundleIdentifier, bounds, window.safeAreaInsets,
            estimatedNativeSize);
    MFSmallWindowStartupRoleGeometry geometry =
        MFSmallWindowResolveStartupRoleGeometry(presentation, role);
    if (!presentation.valid || !geometry.valid) {
        window.hidden = YES;
        window.rootViewController = nil;
        self.metadata = @{
            @"available": @NO,
            @"reason": @"invalid-startup-role-geometry",
            @"geometry": MFPlaceholderGeometryMetadata(
                presentation, geometry, estimatedNativeSize, @"estimated")
        };
        return NO;
    }

    NSDictionary<NSString *, id> *providerMetadata = nil;
    UIView *contentView = [self.provider
        representationViewForBundleIdentifier:bundleIdentifier
                                         frame:CGRectMake(
                                             0.0, 0.0,
                                             geometry.contentSize.width,
                                             geometry.contentSize.height)
                                      metadata:&providerMetadata];
    if (contentView == nil) {
        window.hidden = YES;
        window.rootViewController = nil;
        self.metadata = @{
            @"available": @NO,
            @"reason": @"placeholder-provider-unavailable"
        };
        return NO;
    }

    contentView.userInteractionEnabled = NO;
    contentView.center = CGPointMake(
        geometry.contentCenter.x, geometry.contentCenter.y);
    [rootController.view addSubview:contentView];
    contentView.alpha = 0.0;
    contentView.transform = CGAffineTransformMakeScale(
        geometry.roleScale * 0.94, geometry.roleScale * 0.94);

    NSMutableDictionary<NSString *, id> *metadata =
        [providerMetadata mutableCopy] ?: [NSMutableDictionary dictionary];
    metadata[@"available"] = @YES;
    metadata[@"visualScope"] = @"local-placeholder-only";
    metadata[@"outsideInputPassThrough"] = @YES;
    metadata[@"workspacePrimaryObscured"] = @NO;
    metadata[@"underlayWindowCompositionAttempted"] = @NO;
    metadata[@"blackFallbackAllowed"] = @NO;
    metadata[@"targetOrientationPolicy"] = orientationPolicy ?: @{};
    metadata[@"geometryPreferenceKeys"] = @{
        @"scale": MFSmallWindowGlobalGeometryPreferenceKey(@"Scale"),
        @"centerXRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterXRatio"),
        @"centerYRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterYRatio"),
        @"miniCenterYRatio": MFSmallWindowGlobalGeometryPreferenceKey(
            !presentation.displayLandscape && presentation.targetLandscape
                ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio")
    };
    metadata[@"geometryStorageScope"] = @"global";
    metadata[@"geometry"] = MFPlaceholderGeometryMetadata(
        presentation, geometry, estimatedNativeSize, @"estimated");
    self.metadata = [metadata copy];
    self.window = window;
    self.contentView = contentView;
    self.generation += 1;
    NSUInteger generation = self.generation;

    window.hidden = NO;
    [UIView animateWithDuration:0.16 animations:^{
        contentView.alpha = 1.0;
        contentView.transform = CGAffineTransformMakeScale(
            geometry.roleScale, geometry.roleScale);
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(14.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.generation == generation) {
            [self hideAnimated:NO];
        }
    });
    return YES;
}

- (NSDictionary<NSString *, id> *)reconcileForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                nativeHostSize:
        (CGSize)nativeHostSize
                                                     role:
        (MFSmallWindowStartupRole)role
                                                presenter:
        (MFSmallWindowShellPresenter *)presenter {
    MFPassThroughWindow *window = self.window;
    UIView *contentView = self.contentView;
    if (window == nil || contentView == nil || presenter == nil ||
        bundleIdentifier.length == 0 || nativeHostSize.width <= 0.0 ||
        nativeHostSize.height <= 0.0) {
        return nil;
    }

    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&currentOrientation, NULL);
    NSDictionary<NSString *, id> *orientationPolicy = nil;
    CGSize targetSize = MFPlaceholderEstimatedNativeSize(
        bundleIdentifier, window.bounds, currentOrientation,
        &orientationPolicy);
    // A live native host is authoritative when the installed-orientation
    // policy is unconstrained.
    if (![orientationPolicy[@"constrained"] boolValue]) {
        targetSize = nativeHostSize;
    }

    MFSmallWindowPresentationGeometry presentation =
        MFPlaceholderPresentationGeometry(
            bundleIdentifier, window.bounds, window.safeAreaInsets,
            targetSize);
    MFSmallWindowStartupRoleGeometry geometry =
        MFSmallWindowResolveStartupRoleGeometry(presentation, role);
    if (!presentation.valid || !geometry.valid) {
        return nil;
    }

    NSDictionary<NSString *, id> *shell = [presenter diagnosticSnapshot];
    CGRect actualShellFrame = CGRectFromString(
        [shell[@"shellFrame"] isKindOfClass:NSString.class] ?
            shell[@"shellFrame"] : @"");
    CGRect expectedShellFrame = MFPlaceholderCGRectFromGeometryRect(
        geometry.shellVisualFrame);
    double shellDelta = CGRectIsEmpty(actualShellFrame) ? INFINITY :
        MFSmallWindowGeometryRectMaximumDelta(
            MFPlaceholderGeometryRectFromCGRect(expectedShellFrame),
            MFPlaceholderGeometryRectFromCGRect(actualShellFrame));
    CGRect targetFrame = MFPlaceholderCGRectFromGeometryRect(
        geometry.contentVisualFrame);
    BOOL usedShellOrigin = !CGRectIsEmpty(actualShellFrame) &&
        isfinite(actualShellFrame.origin.x) &&
        isfinite(actualShellFrame.origin.y);
    if (usedShellOrigin) {
        targetFrame.origin = actualShellFrame.origin;
    }
    CGRect frameBefore = contentView.frame;
    [contentView.layer removeAllAnimations];
    [UIView performWithoutAnimation:^{
        contentView.bounds = CGRectMake(
            0.0, 0.0,
            geometry.contentSize.width, geometry.contentSize.height);
        contentView.center = CGPointMake(
            CGRectGetMidX(targetFrame), CGRectGetMidY(targetFrame));
        contentView.transform = CGAffineTransformMakeScale(
            geometry.roleScale, geometry.roleScale);
        contentView.alpha = 1.0;
        [contentView setNeedsLayout];
        [contentView layoutIfNeeded];
    }];

    double placeholderDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFPlaceholderGeometryRectFromCGRect(targetFrame),
        MFPlaceholderGeometryRectFromCGRect(contentView.frame));
    double reconciliationDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFPlaceholderGeometryRectFromCGRect(frameBefore),
        MFPlaceholderGeometryRectFromCGRect(targetFrame));
    BOOL aligned = isfinite(shellDelta) &&
        shellDelta <= MFStartupPlaceholderAlignmentTolerance &&
        placeholderDelta <= MFStartupPlaceholderAlignmentTolerance;
    NSDictionary<NSString *, id> *alignment = @{
        @"targetContentFrame": NSStringFromCGRect(targetFrame),
        @"actualPlaceholderFrame": NSStringFromCGRect(contentView.frame),
        @"expectedShellFrame": NSStringFromCGRect(expectedShellFrame),
        @"actualShellFrame": NSStringFromCGRect(actualShellFrame),
        @"placeholderFrameDeltaMaxPoints": @(placeholderDelta),
        @"shellFrameDeltaMaxPoints": isfinite(shellDelta) ?
            @(shellDelta) : @(-1.0),
        @"estimatedToNativeFrameDeltaMaxPoints": @(reconciliationDelta),
        @"alignmentTolerancePoints": @(
            MFStartupPlaceholderAlignmentTolerance),
        @"aligned": @(aligned),
        @"createdSecondCard": @NO,
        @"targetOriginSource": usedShellOrigin ?
            @"attached-presenter-shell" : @"shared-geometry"
    };
    NSMutableDictionary<NSString *, id> *metadata =
        [self.metadata mutableCopy] ?: [NSMutableDictionary dictionary];
    metadata[@"geometry"] = MFPlaceholderGeometryMetadata(
        presentation, geometry, targetSize,
        @"target-orientation-policy-reconciled");
    metadata[@"observedNativeHostSize"] = NSStringFromCGSize(nativeHostSize);
    metadata[@"targetOrientationPolicy"] = orientationPolicy ?: @{};
    metadata[@"alignment"] = alignment;
    self.metadata = [metadata copy];
    return alignment;
}

- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded {
    self.window.alpha = occluded ? 0.0 : 1.0;
    self.window.userInteractionEnabled = !occluded;
}

- (void)hideAnimated:(BOOL)animated {
    self.generation += 1;
    NSUInteger generation = self.generation;
    MFPassThroughWindow *window = self.window;
    UIView *contentView = self.contentView;
    void (^cleanup)(void) = ^{
        if (self.generation != generation || self.window != window) {
            return;
        }
        window.hidden = YES;
        window.rootViewController = nil;
        self.window = nil;
        self.contentView = nil;
    };
    if (!animated || window == nil || contentView == nil) {
        cleanup();
        return;
    }
    [UIView animateWithDuration:0.16
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionCurveEaseOut
                     animations:^{
        contentView.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        cleanup();
    }];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"available": @(self.window != nil),
        @"hidden": @(self.window == nil ? YES : self.window.hidden),
        @"windowAlpha": @(self.window == nil ? -1.0 : self.window.alpha),
        @"windowInteractionEnabled": @(
            self.window != nil && self.window.userInteractionEnabled),
        @"contentAlpha": @(
            self.contentView == nil ? -1.0 : self.contentView.alpha),
        @"generation": @(self.generation),
        @"outsideInputPassThrough": @YES,
        @"metadata": self.metadata ?: @{}
    };
}

@end
