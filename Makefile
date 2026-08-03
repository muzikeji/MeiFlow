THEOS ?= $(abspath ../theos-roothide)

TARGET = iphone:clang:latest:17.0
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NotificationBridge

NotificationBridge_FILES = Tweak.xm NBAppRegistry.m NBNotificationEvent.m NBBarrageController.m NBBarrageGeometry.c NBBridgeTransport.m NBForegroundBarrageClient.m
NotificationBridge_CFLAGS = -fobjc-arc -Wall -Wextra
NotificationBridge_CODESIGN_FLAGS = -S -Cadhoc
NotificationBridge_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
