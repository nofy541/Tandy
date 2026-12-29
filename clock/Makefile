ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:18.0
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = TandyClock
TandyClock_FILES = Tweak.xm TandyClock.mm
TandyClock_CFLAGS = -fobjc-arc -Wall -Wextra
TandyClock_FRAMEWORKS = UIKit ImageIO QuartzCore CoreGraphics
TandyClock_LDFLAGS = -Wl,-fatal_warnings
include $(THEOS_MAKE_PATH)/tweak.mk
