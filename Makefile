THEOS ?= $(abspath ../theos-roothide)

TARGET = iphone:clang:latest:14.0
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MeiFlow

MeiFlow_FILES = Tweak.xm MFAppRegistry.m MFNotificationEvent.m MFBarrageController.m MFBarrageGeometry.c MFBridgeTransport.m MFForegroundBarrageClient.m SmallWindow/MFSmallWindowState.c SmallWindow/MFSmallWindowRequest.m SmallWindow/MFSmallWindowCoordinator.m SmallWindow/MFSceneSessionProviderIOS17.m SmallWindow/MFFlymeWindowShellPresenter.m SmallWindow/MFSmallWindowFunctionalTestController.m SmallWindow/MFSmallWindowRuntimeCapabilities.m SmallWindow/MFSmallWindowSceneDiscovery.m SmallWindow/MFSmallWindowHostConstructionProbe.m SmallWindow/MFSmallWindowLifecycleProbe.m SmallWindow/MFSceneTransactionRuntimeProbe.m SmallWindow/MFSceneWorkspaceOwnershipProbe.m SmallWindow/MFTrollOpenEntityInitializerObserver.m SmallWindow/MFSmallWindowRuntimeProbe.m
MeiFlow_CFLAGS = -fobjc-arc -Wall -Wextra
MeiFlow_CODESIGN_FLAGS = -S -Cadhoc
MeiFlow_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
