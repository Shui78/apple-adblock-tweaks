export TARGET = iphone:clang:latest:14.0
export ARCHS = arm64
export DEBUG = 0
export FINALPACKAGE = 1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CMCCNoAd

CMCCNoAd_FILES = Tweak.xm SADCore.m CMCCAdBlock.m CMCCLog.m CMCCSubstrateShim.m
CMCCNoAd_CFLAGS = -fobjc-arc -Wall -Wno-unused-function -Wno-unused-parameter -Wno-deprecated-declarations
CMCCNoAd_FRAMEWORKS = UIKit Foundation QuartzCore CoreMotion StoreKit WebKit

include $(THEOS_MAKE_PATH)/tweak.mk
