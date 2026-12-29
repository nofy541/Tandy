ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:27.3
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk
# Current Apple ld rejects this obsolete Theos flag under -fatal_warnings.
# Remove only the obsolete option; retain strict checking of ABI warnings.
_THEOS_TARGET_LDFLAGS := $(filter-out -multiply_defined suppress,$(_THEOS_TARGET_LDFLAGS))
TWEAK_NAME = TandyClock
TandyClock_FILES = Tweak.xm TandyClock.mm
TandyClock_CFLAGS = -fobjc-arc -Wall -Wextra
TandyClock_FRAMEWORKS = UIKit ImageIO QuartzCore CoreGraphics
TandyClock_LDFLAGS = -Wl,-fatal_warnings
include $(THEOS_MAKE_PATH)/tweak.mk
