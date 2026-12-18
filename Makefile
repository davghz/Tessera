# Built ON the phone (clang-16 + theos iPhoneOS15.6.sdk), like ~/Projects/GlassFour.
SHELL := $(if $(wildcard /var/jb/usr/bin/sh),/var/jb/usr/bin/sh,/bin/sh)
THEOS ?= /var/mobile/theos
SDKROOT ?= $(THEOS)/sdks/iPhoneOS15.6.sdk
HELIX_FRAMEWORKS ?= /var/jb/Library/Frameworks
CLANG ?= clang-16
SIGN ?= ldid
FLAGS = -target arm64-apple-ios15.0 -isysroot $(SDKROOT) -fobjc-arc -fblocks -O2 $(EXTRA_CFLAGS) -Wall -Wextra -Werror -Wno-unused-parameter -Icore -Itweak
CORE_SOURCES = $(wildcard core/*.m)
SETTINGS_SOURCES = $(filter-out prefs/TSPreferences.m,$(wildcard prefs/*.m)) $(CORE_SOURCES)
SETTINGS_HEADERS = $(wildcard prefs/*.h core/*.h)
SETTINGS_FRAMEWORKS = -framework Foundation -framework UIKit -framework CoreGraphics -framework ImageIO
SOURCES = $(CORE_SOURCES) $(wildcard tweak/*.m)
BUILD_DIR = build
ifeq ($(TESSERA_ACCEPTANCE),1)
BUILD_DIR = build/acceptance
SOURCES += tools/TSBannerProbe.m tools/TSSearchProbe.m
FLAGS += -DTS_TRACE_CLIENTS=1
endif
ifeq ($(INAPP_ACCEPTANCE),1)
BUILD_DIR = build/inapp-acceptance
SOURCES += tools/TSInterfaceProbe.m tools/TSPhoneKeypadProbe.m
FLAGS += -DTS_TRACE_CLIENTS=1 -DTS_INTERFACE_PROBE=1
endif
HEADERS = $(wildcard core/*.h) $(wildcard tweak/*.h)
VERSION := $(shell awk '/^Version:/{print $$2}' control)
DEB = packages/com.davgz.tessera_$(VERSION)_iphoneos-arm64.deb
LAUNCHER = $(BUILD_DIR)/Tessera
DYLIB = $(BUILD_DIR)/Tessera.dylib
PREFS = $(BUILD_DIR)/TesseraPrefs
PRIVATE_FRAMEWORKS ?= $(THEOS)/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks
STAGE = build/stage

.PHONY: all package
all: package

$(DYLIB): $(SOURCES) $(HEADERS) Makefile
	@mkdir -p $(BUILD_DIR)
	$(CLANG) $(FLAGS) -dynamiclib $(SOURCES) -framework Foundation -framework UIKit -framework PhotosUI -framework CoreGraphics -framework ImageIO -framework QuartzCore -framework CoreImage -F$(HELIX_FRAMEWORKS) -framework Helix -install_name @rpath/Tessera.dylib -o $@
	$(SIGN) -S $@

$(PREFS): prefs/TSPreferences.m $(SETTINGS_SOURCES) $(SETTINGS_HEADERS) Makefile
	@mkdir -p $(BUILD_DIR)
	$(CLANG) $(FLAGS) -bundle prefs/TSPreferences.m $(SETTINGS_SOURCES) $(SETTINGS_FRAMEWORKS) -F$(PRIVATE_FRAMEWORKS) -framework Preferences -o $@
	$(SIGN) -S $@

$(LAUNCHER): launcher/main.m $(SETTINGS_SOURCES) $(SETTINGS_HEADERS) launcher/entitlements.plist Makefile
	@mkdir -p $(BUILD_DIR)
	$(CLANG) $(FLAGS) launcher/main.m $(SETTINGS_SOURCES) $(SETTINGS_FRAMEWORKS) -o $@
	$(SIGN) -Slauncher/entitlements.plist $@

# The stage directory is a fixed path under build/, recreated each time.
package: $(DYLIB) $(PREFS) $(LAUNCHER) control Tessera.plist
	@mkdir -p packages $(STAGE)
	@find $(STAGE) -mindepth 1 -delete
	@mkdir -p $(STAGE)/DEBIAN $(STAGE)/var/jb/Library/MobileSubstrate/DynamicLibraries $(STAGE)/var/jb/Library/Themes
	@sed 's/^Version:.*/Version: $(VERSION)/' control > $(STAGE)/DEBIAN/control
	@install -m 755 $(DYLIB) $(STAGE)/var/jb/Library/MobileSubstrate/DynamicLibraries/
	@install -m 644 Tessera.plist $(STAGE)/var/jb/Library/MobileSubstrate/DynamicLibraries/
	@install -m 755 layout/DEBIAN/postinst layout/DEBIAN/prerm layout/DEBIAN/postrm $(STAGE)/DEBIAN/
	@cp -R layout/Library $(STAGE)/var/jb/
	@mkdir -p $(STAGE)/var/jb/Applications/Tessera.app
	@sed 's/PACKAGE_VERSION/$(VERSION)/g' launcher/Info.plist > $(STAGE)/var/jb/Applications/Tessera.app/Info.plist
	@install -m 755 $(LAUNCHER) $(STAGE)/var/jb/Applications/Tessera.app/Tessera
	@install -m 644 launcher/Icons/*.png $(STAGE)/var/jb/Applications/Tessera.app/
	@install -m 755 $(PREFS) $(STAGE)/var/jb/Library/PreferenceBundles/TesseraPrefs.bundle/
	dpkg-deb -Zxz --root-owner-group --build $(STAGE) $(DEB)
	@echo $(DEB)
