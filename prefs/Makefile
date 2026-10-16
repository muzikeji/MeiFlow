TARGET = iphone:clang:latest:17.1
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = MeiFlowPrefs

MeiFlowPrefs_FILES = MFRootListController.m MFSettingsSubpageController.m MFIntegerSliderCell.m MFLauncherOrbSettingsController.m MFLauncherOrbImagePicker.m ../Runtime/MFLauncherOrbImageStore.m MFDiagnosticSettingsUI.m MFDiagnosticClientTransport.m ../Runtime/Diagnostics/MFDiagnosticPaths.m ../Runtime/Diagnostics/MFDiagnosticArchive.m ../Runtime/Diagnostics/MFDiagnosticIdentityReporter.m MFConversationBlacklistPlatformsController.m MFQQBlacklistLivePreviewClient.m ../QuickReply/MFQQBlacklistLivePreview.m ../QuickReply/MFQuickReplyDockPreferences.m ../QuickReply/MFQuickReplyPseudonymPreferences.m ../QuickReply/MFQuickReplySpringBoardStore.m
MeiFlowPrefs_FRAMEWORKS = UIKit ImageIO PhotosUI UniformTypeIdentifiers
MeiFlowPrefs_INSTALL_PATH = /Library/PreferenceBundles
MeiFlowPrefs_CFLAGS = -fobjc-arc -Wall -Wextra -I$(THEOS_PROJECT_DIR)/..
MeiFlowPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup
MeiFlowPrefs_LIBRARIES = z

include $(THEOS_MAKE_PATH)/bundle.mk
