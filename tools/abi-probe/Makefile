THEOS ?= $(abspath ../../../theos-roothide)
TARGET = iphone:clang:latest:15.0
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MeiFlowABIProbe
MeiFlowABIProbe_FILES = MeiFlowABIProbe.m
MeiFlowABIProbe_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-variable
MeiFlowABIProbe_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
