# 灵动岛皮卡丘 —— 越狱插件（SpringBoard 注入）
# 出包：make clean package THEOS_PACKAGE_SCHEME=rootless / roothide

ARCHS = arm64 arm64e
TARGET = iphone:clang:16.0:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = IslandPika
IslandPika_FILES = Tweak.xm IPPetArt.m
IslandPika_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore ImageIO AVFoundation
IslandPika_CFLAGS = -I. -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable

BUNDLE_NAME = IslandPikaPrefs
IslandPikaPrefs_FILES = IslandPikaPrefs/IslandPikaPrefsListController.m IslandPikaPrefs/IPPetGridCell.m IPPetArt.m
IslandPikaPrefs_INSTALL_PATH = /Library/PreferenceBundles
IslandPikaPrefs_FRAMEWORKS = UIKit PhotosUI ImageIO
IslandPikaPrefs_CFLAGS = -I. -IHeaders -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable
IslandPikaPrefs_LDFLAGS = -undefined dynamic_lookup
IslandPikaPrefs_RESOURCE_DIRS = Resources
IslandPikaPrefs_CODESIGN_FLAGS = -Sentitlements/IslandPikaPrefs.entitlements

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

after-package::
	@mkdir -p packages
	@cp -f $(THEOS_PACKAGE_DIR)/*.deb packages/ 2>/dev/null || true
	@ls -l packages 2>/dev/null || true
