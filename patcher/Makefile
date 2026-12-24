# Meow Patcher — SwiftUI app built with Theos on Linux/WSL.
# Toolchain + OpenSSL: scripts/setup-toolchain.sh (once). Build: scripts/build-patcher.sh.
PATCHER_DEPS ?= $(HOME)/patcher-deps
SDKBINPATH := $(PATCHER_DEPS)/swift-tc/linux/iphone/bin
SWIFTBINPATH := $(SDKBINPATH)
OPENSSL_DIR ?= $(PATCHER_DEPS)/openssl-ios

TARGET := iphone:clang:15.6:15.0
ARCHS = arm64
PACKAGE_FORMAT = ipa
INSTALL_TARGET_PROCESSES = MeowPatcher

include $(THEOS)/makefiles/common.mk

ZSIGN = vendor/zsign/src
MINIZIP = $(ZSIGN)/third-party/minizip

APPLICATION_NAME = MeowPatcher

MeowPatcher_FILES = $(shell find Sources -name '*.swift') \
	Bridge/ObjCTry.m \
	Bridge/ZSignBridge.cpp \
	$(filter-out $(ZSIGN)/zsign.cpp,$(wildcard $(ZSIGN)/*.cpp)) \
	$(wildcard $(ZSIGN)/common/*.cpp) \
	$(MINIZIP)/ioapi.c $(MINIZIP)/unzip.c $(MINIZIP)/zip.c

MeowPatcher_SWIFT_BRIDGING_HEADER = Bridge/MeowPatcher-Bridging-Header.h
MeowPatcher_SWIFTFLAGS = -IBridge
# Third-party C/C++ is built as-is; enable security format warnings on first-party Bridge sources.
MeowPatcher_CFLAGS = -IBridge -I$(ZSIGN) -I$(ZSIGN)/common -I$(MINIZIP) -I$(OPENSSL_DIR)/include \
	-DNOCRYPT -DNOUNCRYPT -Wno-everything
Bridge/ZSignBridge.cpp_CFLAGS = -Wall -Wextra -Wno-unused-parameter -Wformat -Werror=format-security -Wuninitialized
Bridge/ObjCTry.m_CFLAGS = -Wall -Wextra -Wno-unused-parameter -Wformat -Werror=format-security -Wuninitialized
# No -std here: Theos forwards CCFLAGS to swiftc via -Xcc and the ObjC bridging-header PCH rejects it.
MeowPatcher_CCFLAGS = 
MeowPatcher_LDFLAGS = $(OPENSSL_DIR)/lib/libcrypto.a -lz -lc++
MeowPatcher_FRAMEWORKS = UIKit SwiftUI Security Network CryptoKit UniformTypeIdentifiers PhotosUI BackgroundTasks UserNotifications
MeowPatcher_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
