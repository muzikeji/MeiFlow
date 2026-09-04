TARGET = iphone:clang:latest:17.1
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = MeiFlowPrefs

MeiFlowPrefs_FILES = MFRootListController.m MFConversationBlacklistPlatformsController.m MFQQBlacklistLivePreviewClient.m ../QuickReply/MFQQBlacklistLivePreview.m ../QuickReply/MFQuickReplyDockPreferences.m ../QuickReply/MFQuickReplyPseudonymPreferences.m ../QuickReply/MFQuickReplySpringBoardStore.m
MeiFlowPrefs_FRAMEWORKS = UIKit
MeiFlowPrefs_INSTALL_PATH = /Library/PreferenceBundles
MeiFlowPrefs_CFLAGS = -fobjc-arc -Wall -Wextra
MeiFlowPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk
