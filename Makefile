TARGET := iphone:clang:16.5:15.0
THEOS_PACKAGE_SCHEME := roothide
ARCHS = arm64e
DEBUG = 0
FINALPACKAGE = 1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NeteaseLyricsSource
NeteaseLyricsSource_FILES = Tweak.xm
NeteaseLyricsSource_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-parameter
NeteaseLyricsSource_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
