THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:15.6:15.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = BearReborn

BearReborn_FILES = Tweak.x
BearReborn_CFLAGS = -fobjc-arc
BearReborn_FRAMEWORKS = UIKit AVFoundation Photos

include $(THEOS_MAKE_PATH)/tweak.mk
