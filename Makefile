THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:15.6:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = Tumblr

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = BearReborn

BearReborn_FILES = Tweak.x
BearReborn_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
BearReborn_FRAMEWORKS = UIKit AVFoundation CoreMedia Photos

include $(THEOS_MAKE_PATH)/tweak.mk
