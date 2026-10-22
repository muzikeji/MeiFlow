#import "MFSmallWindowService.h"
#import <UIKit/UIKit.h>

@class MFSmallWindowRouter;
@class MFFullscreenShrinkGestureRecognizer;

// The service methods the composition root hands events to (audit D20). The
// implementations live in the service's slices; this header only lets
// MFSmallWindowComposition.m call them.
@interface MFSmallWindowService (Composition)

- (MFSmallWindowRouter *)routingComponent;

- (void)clearLegacyReportKeys;
- (void)handleSwitcherWindowVisibilityNotification:(NSNotification *)notification;
- (void)handleSystemLockStateDidChangeNotification:(NSNotification *)notification;
- (void)handlePreferencesDidChangeNotification:(NSNotification *)notification;
- (void)handleSystemAppSwitcherStateDidChangeNotification:(NSNotification *)notification;
- (void)handleForegroundDisplayStateDidChangeNotification:(NSNotification *)notification;
- (void)handleAppDiagnosticPulse:(NSNotification *)notification;
- (void)handleFrontDisplayDidChangeAtRoot:(id)frontDisplay;
- (void)handleSceneHandle:(id)sceneHandle didDestroySceneAtRoot:(id)scene;
- (void)handleWorkspaceRouteObservationAtRoot:(NSDictionary<NSString *, id> *)observation;
- (void)handleScenePresenterOwnerObservation:(NSDictionary<NSString *, id> *)observation;
- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                    fromSource:(MFSmallWindowRequestSource)source
                                miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                               anchorSideValid:(BOOL)anchorSideValid
                                       attempt:(NSUInteger)attempt;
- (void)setLauncherAppSelectionExpandedForWorkers:(BOOL)expanded;
- (BOOL)beginFullscreenShrinkTakeoverForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture;
- (void)sampleFullscreenShrinkCandidateForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture;
- (void)handleFullscreenShrinkProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture;
- (void)recordLauncherInteractionEvent:(NSString *)event details:(NSDictionary<NSString *, id> *)details;

@end
