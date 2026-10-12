TARGET = iphone:clang:latest:17.1
ARCHS = arm64e
THEOS_PACKAGE_SCHEME = roothide

include $(THEOS)/makefiles/common.mk
TOOL_NAME = meiflow-diagnostics
meiflow-diagnostics_FILES = main.m MFNativeLogStream.m ../Runtime/Diagnostics/MFDiagnosticPaths.m ../Runtime/Diagnostics/MFDiagnosticSessionStore.m ../Runtime/Diagnostics/MFDiagnosticLogSource.m
meiflow-diagnostics_CFLAGS = -fobjc-arc -Wall -Wextra -I$(THEOS_PROJECT_DIR)/..
meiflow-diagnostics_FRAMEWORKS = Foundation
meiflow-diagnostics_INSTALL_PATH = /usr/bin
meiflow-diagnostics_CODESIGN_FLAGS = -S$(THEOS_PROJECT_DIR)/Diagnostics/entitlements.plist -Cadhoc
include $(THEOS_MAKE_PATH)/tool.mk
