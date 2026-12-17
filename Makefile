# Theos 编译配置
# 默认按 rootless（iOS 15+ 无根越狱，如 Dopamine / palera1n）方式打包
# 如需 rootful（checkra1n / unc0ver 等有根越狱），编译时不要传 THEOS_PACKAGE_SCHEME
THEOS_PACKAGE_SCHEME ?= rootless

TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = AppStore

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AdBlockTweaks

AdBlockTweaks_FILES = Tweak.x
AdBlockTweaks_CFLAGS = -fobjc-arc
AdBlockTweaks_FRAMEWORKS = Foundation UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
