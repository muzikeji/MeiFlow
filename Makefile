THEOS ?= $(abspath ../theos-roothide)

TARGET = iphone:clang:latest:16.0
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MeiFlow MeiFlowCamera

MeiFlow_CFLAGS = -fobjc-arc -Wall -Wextra \
	-I$(THEOS_PROJECT_DIR) \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Core \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Geometry \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Scene \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Presentation \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Interaction \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/Service \
	-I$(THEOS_PROJECT_DIR)/SmallWindow/System

MF_RUNTIME_FILES = \
	Runtime/Diagnostics/MFDiagnosticIdentityReporter.m \
	Runtime/MFAsyncOperationPolicy.c \
	Runtime/MFRuntimeSupport.m \
	Runtime/MFAppClientFlags.m \
	Runtime/MFPreferences.m \
	Runtime/MFPrivateABI.m \
	Runtime/MFInterprocessBridgeCore.m \
	Runtime/MFSceneStateBridge.m \
	Runtime/MFKeyboardStateBridge.m \
	Runtime/MFKeyboardClientRuntime.m \
	Runtime/MFAppLifecycleDiagnostics.m \
	Runtime/MFSystemPresentationDiagnostics.m \
	Runtime/MFCameraAccessState.m \
	Runtime/MFLauncherOrbImageStore.m \
	Runtime/MFLiveObjects.m \
	Runtime/MFNativeApplicationRouter.m \
	Runtime/MFExternalApplicationRouter.m

MF_BARRAGE_FILES = \
	Barrage/MFAppRegistry.m \
	Barrage/MFBarrageComposer.m \
	Barrage/MFBarragePreferences.m \
	Barrage/MFBarrageCoalescer.m \
	Barrage/MFBarrageSpringBoardPipeline.m \
	Barrage/MFNotificationEvent.m \
	Barrage/MFBarrageController.m \
	Barrage/MFBarrageGeometry.c \
	Barrage/MFBarrageEventBridge.m \
	Barrage/MFForegroundBarrageClient.m \
	Runtime/MFAppSceneStatePublisher.m

MF_QUICK_REPLY_FILES = \
	QuickReply/MFNotificationUnreadQueue.m \
	QuickReply/MFQuickReplyVisibleSurface.m \
	QuickReply/MFABIContractMetadata.m \
	QuickReply/MFABICapabilityResolver.m \
	QuickReply/MFNotificationIdentityMaterial.m \
	QuickReply/MFNotificationIdentityEnvelope.m \
	QuickReply/MFQQNotificationIdentityActivationPolicy.m \
	QuickReply/MFQQNotificationServiceIdentity.m \
	QuickReply/MFQQNotificationServiceProtobuf.m \
	QuickReply/MFWeChatNotificationServiceIdentity.m \
	QuickReply/MFWeChatNotificationIdentityActivationPolicy.m \
	QuickReply/MFWeChatLocalNotificationIdentityProducer.m \
	QuickReply/MFAppShortcutPerformer.m \
	QuickReply/MFQuickReplyPseudonymKeyMaterial.m \
	QuickReply/MFDouyinSessionIdentity.m \
	QuickReply/MFDouyinInventoryCache.m \
	QuickReply/MFDouyinRuntimeCapability.m \
	QuickReply/MFDouyinInventoryRefreshPolicy.c \
	QuickReply/MFNotificationIdentityChallenge.m \
	QuickReply/MFQuickReplyLiveDisplayState.m \
	QuickReply/MFQuickSessionDockInteractionPolicy.m \
	QuickReply/MFQuickSessionDockPreferenceNotificationPolicy.c \
	QuickReply/MFQQInventoryRefreshPolicy.c \
	QuickReply/MFQQLiveDisplayNativeKey.m \
	QuickReply/MFQQStableSessionPseudonym.m \
	QuickReply/MFWeChatStableSessionPseudonym.m \
	QuickReply/MFWeChatAvatarCachePolicy.c \
	QuickReply/MFWeChatDisplayCapabilityRegistry.m \
	QuickReply/MFWeChatContextProvider.m \
	QuickReply/MFWeChatLiveDisplayItemBuilder.m \
	QuickReply/MFWeChatLiveDisplayProducer.m \
	QuickReply/MFWeChatSourceRelativeRoutePolicy.c \
	QuickReply/MFWeChatSourceRelativeRouter.m \
	QuickReply/MFQQDisplayCapabilityRegistry.m \
	QuickReply/MFQQAvatarParameterBuilder.m \
	QuickReply/MFQQRemoteNotificationRoute.m \
	QuickReply/MFPlatformConversationABIDiagnosticProbe.m \
	QuickReply/MFQuickReplyPlatform.m \
	QuickReply/MFQuickReplyRetiredData.m \
	QuickReply/MFQuickReplyPseudonymPreferences.m \
	QuickReply/MFQQBlacklistLivePreview.m \
	QuickReply/MFQuickReplyDockProjectionPolicy.m \
	QuickReply/MFPlatformQuickReplyTransport.m \
	QuickReply/MFPlatformQuickReplyRuntime.m \
	QuickReply/MFPlatformQuickReplyHookCoordinator.m \
	QuickReply/MFQuickReplyRuntimeValues.m \
	QuickReply/MFPlatformObservedABIContracts.m \
	QuickReply/MFPlatformNativeAccess.m \
	QuickReply/MFGlobalDockActivationPolicy.c \
	QuickReply/MFGlobalDockActivationCoordinator.m \
	QuickReply/MFQuickSessionDockCoordinator.m \
	QuickReply/MFQuickSessionDockView.m \
	QuickReply/MFWeChatAvatarProvider.m \
	QuickReply/MFWeChatNicknameProvider.m \
	QuickReply/MFWeChatQuickReplyEntry.m \
	QuickReply/MFWeChatSessionInventory.m \
	QuickReply/MFWeChatUnreadEvents.m

MF_SMALL_WINDOW_CORE_FILES = \
	SmallWindow/Core/MFSmallWindowState.c \
	SmallWindow/Core/MFSmallWindowSurfaceLease.c \
	SmallWindow/Core/MFSmallWindowIdentityValidator.m \
	SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c \
	SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c \
	SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c \
	SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m \
	SmallWindow/Core/MFSmallWindowBootstrapRevealPolicy.c \
	SmallWindow/Core/MFSmallWindowOpenTransaction.m \
	SmallWindow/Core/MFSmallWindowSessionRegistry.m \
	SmallWindow/Core/MFSmallWindowSessionContext.m \
	SmallWindow/Core/MFSmallWindowRequest.m \
	SmallWindow/Core/MFSmallWindowRequestOutcome.m \
	SmallWindow/Core/MFSmallWindowCoordinator.m \
	SmallWindow/Core/MFSmallWindowServiceSupport.m \
	SmallWindow/Core/MFOpenTimeline.m

MF_SMALL_WINDOW_GEOMETRY_FILES = \
	SmallWindow/Geometry/MFSmallWindowDisplayBasisPolicy.c \
	SmallWindow/Geometry/MFSmallWindowMorePanelGeometry.c \
	SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c \
	SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c \
	SmallWindow/Geometry/MFSmallWindowInputPolicy.c \
	SmallWindow/Geometry/MFSmallWindowLightweightGeometry.c \
	SmallWindow/Geometry/MFSmallWindowNativeSceneGeometry.c \
	SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c \
	SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c \
	SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.c \
	SmallWindow/Geometry/MFSmallWindowNativeSurfaceReadiness.c \
	SmallWindow/Geometry/MFSmallWindowLandscapeWorkspaceGeometry.c \
	SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.m \
	SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.m \
	SmallWindow/Geometry/MFSmallWindowOrientationGeometry.c \
	SmallWindow/Geometry/MFSmallWindowDisplayBasisGeometry.c \
	SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m \
	SmallWindow/Geometry/MFSmallWindowInstalledOrientationPolicy.m

MF_SMALL_WINDOW_SCENE_FILES = \
	SmallWindow/Scene/MFApplicationLifecycleStore.m \
	SmallWindow/Scene/MFWorkspaceRouteObserver.m \
	SmallWindow/Scene/MFWorkspaceHandoffTransaction.m \
	SmallWindow/Scene/MFWorkspaceVisualHandoff.m \
	SmallWindow/Scene/MFSceneSystemBackgroundTransition.m \
	SmallWindow/Scene/MFSceneOrientationEvidencePolicy.c \
	SmallWindow/Scene/MFSceneExecutionLease.m \
	SmallWindow/Scene/MFScenePresentationLease.m \
	SmallWindow/Scene/MFSceneSurfaceHandoff.m \
	SmallWindow/Scene/MFSceneSurfaceColdCandidate.m \
	SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m \
	SmallWindow/Scene/MFSceneSurfaceHandoffSession.m \
	SmallWindow/Scene/MFSceneSurfaceHandoffSessionProvider.m \
	SmallWindow/Scene/MFSceneSessionRuntimeProbe.m \
	SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m \
	SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m \
	SmallWindow/Scene/MFSceneOrientationSystemObserver.m \
	SmallWindow/Scene/MFExistingSceneSessionProvider.m \
	SmallWindow/Scene/MFScenePreservationResult.m \
	SmallWindow/Scene/MFColdSceneOrientation.m \
	SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m \
	SmallWindow/Scene/MFSceneOwnerHandoffController.m \
	SmallWindow/Scene/MFIOS17SceneSessionProvider.m \
	SmallWindow/Scene/MFSceneTaskLifecycleBridge.m

MF_SMALL_WINDOW_PRESENTATION_FILES = \
	SmallWindow/Presentation/MFSmallWindowVisualTransition.m \
	SmallWindow/Presentation/MFFullscreenShrinkTakeover.m \
	SmallWindow/Presentation/MFFullscreenHandoffCurtain.m \
	SmallWindow/Presentation/MFSmallWindowInteractiveShrink.m \
	SmallWindow/Presentation/MFSceneSurfaceContainerView.m \
	SmallWindow/Presentation/MFPassThroughWindow.m \
	SmallWindow/Presentation/MFKeyboardCarrierController.m \
	SmallWindow/Presentation/MFSmallWindowSurfaceReader.m \
	SmallWindow/Presentation/MFSmallWindowShellPresenter.m \
	SmallWindow/Presentation/MFWorkspaceVisualTransferMonitor.m

MF_SMALL_WINDOW_INTERACTION_FILES = \
	SmallWindow/Interaction/MFFullscreenShrinkGestureGeometry.c \
	SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m \
	SmallWindow/Interaction/MFHomeGestureContinuation.m \
	SmallWindow/Interaction/MFSmallWindowAppCatalog.m \
	SmallWindow/Interaction/MFSmallWindowQuickItem.m \
	Runtime/MFSmallWindowFunctionCatalog.m \
	SmallWindow/Interaction/MFSmallWindowQuickItemProvider.m \
	SmallWindow/Interaction/MFSmallWindowMorePanelController.m \
	SmallWindow/Interaction/MFSystemCornerPanGestureRecognizer.m \
	SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m \
	SmallWindow/Interaction/MFSystemMorePanelDismissGestureRecognizer.m \
	SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m \
	SmallWindow/Interaction/MFLauncherVisibilityLog.m \
	SmallWindow/Interaction/MFSmallWindowLauncherController.m

MF_NOTIFICATION_FILES = \
	Notification/MFNotificationIdentityCandidates.m \
	Notification/MFNotificationBannerDismissal.m \
	Notification/MFNotificationConversationLookup.m \
	Notification/MFNotificationSmallWindowController.m

MF_SMALL_WINDOW_SERVICE_FILES = \
	SmallWindow/System/MFSmallWindowSystemAdaptation.m \
	SmallWindow/System/MFSmallWindowOverlayState.m \
	SmallWindow/System/MFSmallWindowPreferences.m \
	Runtime/MFSystemLockState.m \
	SmallWindow/Service/MFSmallWindowReportStore.m \
	SmallWindow/Service/MFSmallWindowRouter.m \
	SmallWindow/Service/MFSmallWindowWorker.m \
	SmallWindow/Service/MFSmallWindowWorkerExecution.m \
	SmallWindow/Service/MFLandscapeHorizontalResetRequest.m \
	SmallWindow/Service/MFSmallWindowComposition.m \
	SmallWindow/Service/MFSmallWindowService+NotificationOpening.m \
	SmallWindow/Service/MFSmallWindowService.m

MeiFlow_FILES = \
	Tweak.xm Runtime/MFFactoryReset.m \
	$(MF_RUNTIME_FILES) \
	$(MF_BARRAGE_FILES) \
	$(MF_QUICK_REPLY_FILES) \
	$(MF_SMALL_WINDOW_CORE_FILES) \
	$(MF_SMALL_WINDOW_GEOMETRY_FILES) \
	$(MF_SMALL_WINDOW_SCENE_FILES) \
	$(MF_SMALL_WINDOW_PRESENTATION_FILES) \
	$(MF_SMALL_WINDOW_INTERACTION_FILES) \
	$(MF_NOTIFICATION_FILES) \
	$(MF_SMALL_WINDOW_SERVICE_FILES)
MeiFlow_CODESIGN_FLAGS = -S -Cadhoc
MeiFlow_FRAMEWORKS = UIKit AVFoundation ImageIO

MeiFlowCamera_FILES = Runtime/MFCameraDaemon.m Runtime/MFPrivateABI.m Runtime/MFCameraAccessState.m Runtime/MFRuntimeSupport.m Runtime/MFInterprocessBridgeCore.m Runtime/Diagnostics/MFDiagnosticIdentityReporter.m
MeiFlowCamera_CFLAGS = -fobjc-arc -Wall -Wextra -I$(THEOS_PROJECT_DIR)
MeiFlowCamera_CODESIGN_FLAGS = -S -Cadhoc
MeiFlowCamera_FRAMEWORKS = Foundation

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs Diagnostics
include $(THEOS_MAKE_PATH)/aggregate.mk
