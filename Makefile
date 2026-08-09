THEOS ?= $(abspath ../theos-roothide)

TARGET = iphone:clang:latest:14.0
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MeiFlow

MeiFlow_FILES = Tweak.xm Barrage/MFAppRegistry.m Barrage/MFNotificationEvent.m Barrage/MFBarrageController.m Barrage/MFBarrageGeometry.c Barrage/MFBridgeTransport.m Barrage/MFForegroundBarrageClient.m SmallWindow/MFSmallWindowState.c SmallWindow/MFSmallWindowSurfaceLease.c SmallWindow/MFSmallWindowInteractionGeometry.c SmallWindow/MFSmallWindowLightweightGeometry.c SmallWindow/MFFullscreenShrinkGestureGeometry.c SmallWindow/MFSmallWindowAppCatalog.m SmallWindow/MFSmallWindowOpenTransaction.m SmallWindow/MFSmallWindowSessionRegistry.m SmallWindow/MFSmallWindowSessionContext.m SmallWindow/MFSmallWindowRequest.m SmallWindow/MFSmallWindowEnvironment.m SmallWindow/MFSystemCornerPanGestureRecognizer.m SmallWindow/MFSystemMiniGestureRecognizer.m SmallWindow/MFFullscreenShrinkGestureRecognizer.m SmallWindow/MFApplicationLifecycleStore.m SmallWindow/MFSmallWindowReportStore.m SmallWindow/MFLaunchRepresentationProvider.m SmallWindow/MFWorkspaceRouteObserver.m SmallWindow/MFWorkspaceHandoffTransaction.m SmallWindow/MFScenePresenterOwnerObserver.m SmallWindow/MFPassThroughWindow.m SmallWindow/MFSmallWindowCoordinator.m SmallWindow/MFSceneSessionProviderIOS17.m SmallWindow/MFSmallWindowTaskBridge.m SmallWindow/MFFlymeWindowShellPresenter.m SmallWindow/MFSmallWindowLauncherController.m SmallWindow/MFSmallWindowService.m SmallWindow/MFNotificationSmallWindowController.m SmallWindow/MFNormalAppLaunchObserver.m
MeiFlow_CFLAGS = -fobjc-arc -Wall -Wextra
MeiFlow_CODESIGN_FLAGS = -S -Cadhoc
MeiFlow_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
