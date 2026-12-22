#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/xiaomi/steppe

BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true

# A/B
# SAFETY: `recovery` (dedicated stock recovery_a/b partition) and ALL firmware (xbl/abl/modem/...) are deliberately NOT in
# AB_OTA_PARTITIONS, so a ROM/OTA built from this tree never overwrites them. recovery.img can still be built
# (BOARD_RECOVERYIMAGE_PARTITION_SIZE) for manual testing; it is never flashed by the OTA payload. Do not re-add it here.
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS := \
    boot \
    dtbo \
    init_boot \
    odm \
    product \
    system \
    system_dlkm \
    system_ext \
    vbmeta \
    vbmeta_system \
    vendor \
    vendor_boot \
    vendor_dlkm

# Architecture (64-bit only: ro.product.cpu.abilist=arm64-v8a)
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_VARIANT := generic
# Verified: ro.bionic.cpu_variant not set in stock getprop; kryo300 is correct for malabar
TARGET_CPU_VARIANT_RUNTIME := kryo300

# Audio
$(call soong_config_set, android_hardware_audio, run_64bit, true)

AUDIO_FEATURE_ENABLED_DTS_EAGLE := false
AUDIO_FEATURE_ENABLED_GEF_SUPPORT := true
AUDIO_FEATURE_ENABLED_HW_ACCELERATED_EFFECTS := false
AUDIO_FEATURE_ENABLED_INSTANCE_ID := true
AUDIO_FEATURE_ENABLED_PROXY_DEVICE := true

TARGET_USES_QCOM_MM_AUDIO := true

# Audio HAL, AGM and PAL come from the stock vendor blobs (AIDL pal/agm, libaudiocorehal.qti.so), not from source
TARGET_PROVIDES_AUDIO_HAL := true
TARGET_PROVIDES_LIBAGM := true
TARGET_PROVIDES_LIBAR_PAL := true

# Bootloader
TARGET_BOOTLOADER_BOARD_NAME := steppe
TARGET_NO_BOOTLOADER := true

# Boot image (vendor_boot ramdisk is lz4, header v4)
BOARD_RAMDISK_USE_LZ4 := true
BOARD_BOOT_HEADER_VERSION := 4
BOARD_INIT_BOOT_HEADER_VERSION := 4
BOARD_MKBOOTIMG_ARGS := --header_version $(BOARD_BOOT_HEADER_VERSION)
BOARD_MKBOOTIMG_INIT_ARGS += --header_version $(BOARD_INIT_BOOT_HEADER_VERSION)

# Device trees
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
TARGET_NEEDS_DTBOIMAGE := true

# Display
TARGET_USES_VULKAN := true

# Kernel
BOARD_KERNEL_BASE := 0x00000000
BOARD_KERNEL_PAGESIZE := 4096
BOARD_KERNEL_IMAGE_NAME := Image

# Stock vendor_boot cmdline, minus the stale fingerprints
BOARD_KERNEL_CMDLINE := \
    video=vfb:640x400,bpp=32,memsize=3072000 \
    nosoftlockup \
    console=ttynull \
    qcom_geni_serial.con_enabled=0 \
    swinfo.fingerprint=$(LINEAGE_VERSION) \
    mtdoops.fingerprint=$(LINEAGE_VERSION) \
    erofs.reserved_pages=64 \
    bootconfig

# Verified from `adb shell getprop` (ro.boot.*) and cross-checked against the bootconfig block of the stock vendor_boot.img (OS3.0.313.0; vendor_boot ramdisk and bootconfig are unchanged in OS4.0.6.0)
# usb.dwc3_msm, hypervisor.protected_vm.supported and vendor.qspa are present in stock vendor_boot's bootconfig.
# vendor.qspa=true gates init.qcrild.sh and the qspa_vendor.rc imports; the per-subsystem ro.boot.vendor.qspa.* values come from the bootloader.
BOARD_BOOTCONFIG := \
    androidboot.hardware=qcom \
    androidboot.memcg=1 \
    androidboot.usbcontroller=4e00000.dwc3 \
    androidboot.usb.dwc3_msm=4e00000.hsusb \
    androidboot.load_modules_parallel=true \
    androidboot.hypervisor.protected_vm.supported=true \
    androidboot.vendor.qspa=true \
    androidboot.serialconsole=0

# Bring-up only: build with `export STEPPE_PERMISSIVE=true` (needs a userdebug/eng build, user builds ignore it).
# Same approach as spring, which carried androidboot.selinux=permissive in BOARD_BOOTCONFIG until its real sepolicy landed (f18993a -> 6a6b1a5).
# Never set this for a build handed to testers or released.
ifeq ($(STEPPE_PERMISSIVE),true)
BOARD_BOOTCONFIG += androidboot.selinux=permissive
endif

# Kernel (prebuilt, lives in device/xiaomi/steppe-kernel = repo device_xiaomi_steppe_kernel;
# layout mirrors spring-kernel)
PREBUILT_PATH := device/xiaomi/steppe-kernel
TARGET_NO_KERNEL_OVERRIDE := true
TARGET_KERNEL_SOURCE := $(PREBUILT_PATH)/kernel-headers
BOARD_PREBUILT_DTBIMAGE_DIR := $(PREBUILT_PATH)/images/dtbs/
BOARD_PREBUILT_DTBOIMAGE := $(PREBUILT_PATH)/images/dtbo.img
PRODUCT_COPY_FILES += \
    $(PREBUILT_PATH)/images/kernel:kernel

# Kernel modules
GKI_VERSION := 6.12.69-android16-6-g014ca48a80ee-ab15889839-4k
DLKM_MODULES_PATH := $(PREBUILT_PATH)/modules/vendor_dlkm
RAMDISK_MODULES_PATH := $(PREBUILT_PATH)/modules/vendor_boot
SYSTEM_DLKM_MODULES_PATH := $(PREBUILT_PATH)/modules/system_dlkm/$(GKI_VERSION)

PRODUCT_COPY_FILES += \
    $(call find-copy-subdir-files,*,$(SYSTEM_DLKM_MODULES_PATH)/,$(TARGET_COPY_OUT_SYSTEM_DLKM)/lib/modules/$(GKI_VERSION)/)

BOARD_VENDOR_KERNEL_MODULES := $(wildcard $(DLKM_MODULES_PATH)/*.ko)
BOARD_VENDOR_KERNEL_MODULES_LOAD := $(patsubst %,$(DLKM_MODULES_PATH)/%,$(shell cat $(DLKM_MODULES_PATH)/modules.load))
BOARD_VENDOR_KERNEL_MODULES_BLOCKLIST_FILE := $(DLKM_MODULES_PATH)/modules.blocklist

BOARD_VENDOR_RAMDISK_KERNEL_MODULES := $(wildcard $(RAMDISK_MODULES_PATH)/*.ko)
BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD := $(patsubst %,$(RAMDISK_MODULES_PATH)/%,$(shell cat $(RAMDISK_MODULES_PATH)/modules.load))
BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD := $(patsubst %,$(RAMDISK_MODULES_PATH)/%,$(shell cat $(RAMDISK_MODULES_PATH)/modules.load.recovery))
BOARD_VENDOR_RAMDISK_KERNEL_MODULES_BLOCKLIST_FILE := $(RAMDISK_MODULES_PATH)/modules.blocklist

# Metadata
BOARD_USES_METADATA_PARTITION := true

# Partitions (sizes verified against `fastboot getvar all` and OTA payload)
-include vendor/lineage/config/BoardConfigReservedSize.mk

BOARD_FLASH_BLOCK_SIZE := 262144 # (BOARD_KERNEL_PAGESIZE * 64)

BOARD_BOOTIMAGE_PARTITION_SIZE := 100663296
BOARD_DTBOIMG_PARTITION_SIZE := 75497472
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 104857600
BOARD_INIT_BOOT_IMAGE_PARTITION_SIZE := 8388608
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE := 100663296

BOARD_SUPER_PARTITION_SIZE := 10200547328
BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := odm product system system_dlkm system_ext vendor vendor_dlkm
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 10190061568 # from OTA payload (super - 10 MiB)

# Stock uses EROFS for every logical partition (and the stock kernel mounts it at first stage), so we build EROFS too
BOARD_ODMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_DLKMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_VENDOR_DLKMIMAGE_FILE_SYSTEM_TYPE := erofs

TARGET_COPY_OUT_ODM := odm
TARGET_COPY_OUT_PRODUCT := product
TARGET_COPY_OUT_SYSTEM := system
TARGET_COPY_OUT_SYSTEM_DLKM := system_dlkm
TARGET_COPY_OUT_SYSTEM_EXT := system_ext
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_VENDOR_DLKM := vendor_dlkm

# Platform
BOARD_USES_QCOM_HARDWARE := true
TARGET_BOARD_PLATFORM := malabar

# malabar is part of the UM 6.6 family in our hardware/qcom-caf/common fork (resolves to the sm8750 HAL namespaces),
# but the stock gralloc has no UBWCP support (no libubwcp), unlike the other 6.1/6.6 platforms
TARGET_GRALLOC_HANDLE_HAS_UBWCP_FORMAT := false

# Properties
TARGET_ODM_PROP += $(DEVICE_PATH)/properties/odm.prop
TARGET_PRODUCT_PROP += $(DEVICE_PATH)/properties/product.prop
TARGET_SYSTEM_PROP += $(DEVICE_PATH)/properties/system.prop
TARGET_SYSTEM_EXT_PROP += $(DEVICE_PATH)/properties/system_ext.prop
TARGET_VENDOR_PROP += $(DEVICE_PATH)/properties/vendor.prop

# Recovery
BOARD_EXCLUDE_KERNEL_FROM_RECOVERY_IMAGE := true
# OrangeFox branch only: the recovery ramdisk gets the recovery-oriented fstab (ext4+erofs
# pairs for the logical partitions, /cache on `rescue`, usbotg/sdcard). The AOSP
# first-stage fstab stays rootdir/etc/fstab.qcom, that is what device.mk installs
# into the vendor_boot ramdisk.
# (OrangeFox still builds under the twrp_steppe product name.)
ifneq ($(filter twrp_steppe,$(TARGET_PRODUCT)),)
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery.fstab
else
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/etc/fstab.qcom
endif
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true

# ---------------------------------------------------------------------------
# OrangeFox Recovery
# ---------------------------------------------------------------------------
# This branch (git branch fox_16.0-new) makes the tree buildable as an
# OrangeFox recovery on the fox_16.0 manifest (export FOX_BUILD_DEVICE=steppe,
# source vendorsetup.sh, lunch twrp_steppe-bp2a-eng, mka recoveryimage).
# OrangeFox-specific FOX_* build vars live in vendorsetup.sh (NOT here —
# OrangeFox ignores FOX_* vars placed in .mk files).
# Nothing here is required by lineage_steppe except the recovery-only block at
# the bottom, which is guarded on the product name (twrp_steppe, which OrangeFox
# still uses).
#
# Recovery image layout is deliberately unchanged. The stock recovery.img of
# OS4.0.6.0.XAVMIXM is a header-v4 boot image with an EMPTY kernel
# (kernel_size = 0, header v4, lz4-l ramdisk, AVBv2 - checked on the dump), so
# the bootloader takes the kernel from boot/vendor_boot and only the ramdisk from
# the recovery partition. BOARD_EXCLUDE_KERNEL_FROM_RECOVERY_IMAGE therefore
# stays true, and BOARD_RECOVERY_MKBOOTIMG_ARGS inherits BOARD_MKBOOTIMG_ARGS
# (--header_version 4) by default in build/make/core/Makefile.
# The GKI modules recovery needs come from
# BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD above (the vendor_boot
# modules.load.recovery list, ~250 modules).
TARGET_OTA_ASSERT_DEVICE := steppe,steppe_global

# Crypto: FBE v2 + metadata encryption, exactly the scheme the stock fstab declares
# (see the /data line of rootdir/etc/fstab.qcom and recovery.fstab:
# fileencryption=...v2+inlinecrypt_optimized+wrappedkey_v0,
# metadata_encryption=...wrappedkey_v0, keyblobs in /metadata/vold/metadata_encryption).
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
TW_USE_FSCRYPT_POLICY := 2
# (TW_FORCE_KEYMASTER_VER was tried and removed: in twrp-16.0 the keymaster_ver property is only logged,
# nothing consumes it; decryption goes vold -> keystore2 -> KeyMint AIDL HAL, which ships in recovery/root/vendor.)
# TW_INCLUDE_OMAPI is deliberately NOT set (2026-12-07): it starts se_omapi, which asks servicemanager for
# android.hardware.secure_element.ISecureElement/eSE1 about once a second ("Could not find 'aidl/...eSE1' for
# ctl.interface_start", ~140 init errors per boot) because no secure-element HAL exists in recovery. Unlock goes
# through MiWeaver (TEE, /odm/bin/hw/android.hardware.weaver) and KeyMint, neither of which uses OMAPI.

# Display / input
TW_THEME := portrait_hdpi

# Vibration: no TWRP haptics flag is needed. TW_USE_QCOM_HAPTICS is not a TWRP flag (vendor/twrp ignores it), and the
# stock vibrator HAL (vendor.qti.hardware.vibrator.service + PAL) is not in this ramdisk. TWRP's default path writes
# /sys/class/leds/vibrator/{duration,activate}, which only exist once trigger=transient is set (stock vibrator rc does
# that at late-init); steppe-vibrator-init.sh (zz_steppe.rc section 10) does the same. qcom-hv-haptics.ko is in
# modules.load.recovery.

# Same node init.recovery.qcom.rc already writes (stock: 200), and it has a
# max_brightness attribute (chowned in the stock init.qcom.rc).
TW_BRIGHTNESS_PATH := "/sys/class/backlight/panel0-backlight/brightness"
TW_MAX_BRIGHTNESS := 2047
TW_DEFAULT_BRIGHTNESS := 200
TW_SCREEN_BLANK_ON_BOOT := true
TW_STATUS_ICONS_ALIGN := center
# Xiaomi touch exposes a virtual mouse node (/dev/hbtp_vm, see the stock vendor ueventd.rc),
# but that node does not exist here: recovery only ever saw `uinput-goodix` (KEY_ events
# only) next to the real Novatek panel (NVTCapacitiveTouchScreen). TWRP compares the whole
# EVIOCGNAME, so blacklist the node that actually appears.
TW_INPUT_BLACKLIST := "uinput-goodix"

# Tools
TW_INCLUDE_REPACKTOOLS := true
TW_INCLUDE_RESETPROP := true
TW_INCLUDE_LIBRESETPROP := true
TW_INCLUDE_LPTOOLS := true
TW_INCLUDE_LPDUMP := true
TW_INCLUDE_FASTBOOTD := true
TW_INCLUDE_7ZA := true
TW_INCLUDE_ZSTD := true
TW_EXCLUDE_TWRPAPP := true
TW_HAS_EDL_MODE := true
TW_USE_DMCTL := true

# Filesystems / storage
RECOVERY_SDCARD_ON_DATA := true
BOARD_HAS_LARGE_FILESYSTEM := true
TW_INCLUDE_NTFS_3G := true
TW_INCLUDE_FUSE_EXFAT := true
TW_INCLUDE_FUSE_NTFS := true
TARGET_USES_MKE2FS := true

# Debug
TARGET_USES_LOGD := true
TWRP_INCLUDE_LOGCAT := true

# Misc
TARGET_RECOVERY_QCOM_RTC_FIX := true
# TW_QCOM_ATS_OFFSET must be an INTEGER (vendor/twrp BoardConfigSoong.mk:265, soong_config_set_int); `true` broke the
# 2026-12-07 build ("soong_config_set_int called with non-integer value true"). The RTC is already right (TWRP shows
# UTC+0 correctly), only the zone was wrong, so no offset is set.
TW_EXTRA_LANGUAGES := true
TW_USE_SERIALNO_PROPERTY_FOR_DEVICE_ID := true
TW_DEVICE_VERSION := steppe-A17-0.1

# Recovery-only globals. These must equal the installed ROM's values, not exceed them:
# KeyMint binds the userdata keyblobs to the OS version / patch level that wrote
# them. Claiming something newer (this block used to say 99.87.36 / 2099-12-31)
# makes the TA answer KEY_REQUIRES_UPGRADE (-62), the following upgrade is refused
# (-38) and the DEK never unwraps -- i.e. decryption fails even with a working HAL.
# Values come from the A17 dump (OS4.0.6.0): system ro.build.version.security_patch=2026-11-01,
# ro.vendor.build.security_patch=2026-08-05 (= VENDOR_SECURITY_PATCH), release 17.
# Since 2026-12-09 these are only the FALLBACK: TW_OVERRIDE_SYSTEM_PROPS below replaces them at boot
# with the installed system's values (GSI / OTA newer than this build). Never set a fake future date.
# Guarded on the product name so lineage_steppe keeps its values.
# PLATFORM_VERSION_LAST_STABLE is what build/make/core/sysprop.mk bakes into
# ro.build.version.release (PLATFORM_VERSION only becomes ro.build.version.release_or_codename),
# and KeyMint's GetOsVersion() reads ro.build.version.release: with the tree default 16 the HAL
# reports blob version 160000 for a keyblob written at 170000, the TA answers -62
# KEY_REQUIRES_UPGRADE and the DEK never unwraps. So LTS must be 17 too. cts.mk asserts LTS appears
# in cts/tests/tests/os/assets/platform_releases.txt (fox_16.0 only knows 14/15/16), which is why
# tools/fox-build.sh appends 17 to that file before lunch.
ifneq ($(filter twrp_steppe,$(TARGET_PRODUCT)),)
PLATFORM_VERSION := 17
PLATFORM_VERSION_LAST_STABLE := 17
PLATFORM_SECURITY_PATCH := 2026-11-01
BOOT_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH)

# Runtime patch level (2026-12-09). Before decrypting, TWRP reads these props from the active slot's
# /system build.prop (then /vendor/build.prop) and overrides its own with libresetprop. This runs before
# "Unmounting main partitions", the line steppe-tee-supervisor.sh waits for, so KeyMint starts afterwards.
# Needs TW_INCLUDE_LIBRESETPROP.
# WORKAROUND, do not remove: twrp.cpp reads this flag with EXPAND() (stringify) on a string literal, so the
# FIRST name gets a leading " and the LAST a trailing " and both are never found (seen in the 2026-12-09
# recovery.log: release and vendor patch "not found" although both exist in the dump). The two twrp.pad.*
# entries absorb the quotes; they only cost a few harmless "not found" log lines (twrp.pad.* in /system and
# /vendor). Real props stay in the middle. The recovery.log of 2026-12-20 confirms all real props are found.
# Dropping the quotes on this line would not help: soong/variables.go makeCStringLiteral() turns the value into
# a C literal either way, and twrp.cpp then runs EXPAND() (stringify) on that literal, which keeps its quotes.
# Only patching twrp.cpp would fix it and we do not carry that. (TW_BACKUP_EXCLUSIONS below is used as a plain
# literal, with no EXPAND, so quoted or unquoted it yields the same clean "/data/fonts".)
# release_or_codename (2026-12-20) is read from the installed system like the others, never hardcoded; the
# songyuan reference pins it together with release because KeyMint compares the OS release.
TW_OVERRIDE_SYSTEM_PROPS := "twrp.pad.first;ro.build.version.release;ro.build.version.release_or_codename;ro.build.version.security_patch;ro.vendor.build.security_patch;twrp.pad.last"
TW_OVERRIDE_PROPS_ADDITIONAL_PARTITIONS := "/vendor"
# Android 15+ updatable fonts live in /data/fonts; a restored copy can disagree with the ROM it is restored
# onto, and the system rebuilds it, so it is not worth backing up (same exclusion as the songyuan reference).
TW_BACKUP_EXCLUSIONS := "/data/fonts"
endif

# Sepolicy (Lineage product only: device/qcom/sepolicy_vndr does not exist in the OrangeFox manifest)
ifeq ($(filter twrp_steppe,$(TARGET_PRODUCT)),)
# sm8750 sepolicy_vndr is keyed by platform dir; canoe is the newest one (6.12 generation, has the demura HAL like the stock vendor)
TARGET_SEPOLICY_DIR := canoe
include device/qcom/sepolicy_vndr/SEPolicy.mk

# Steppe/Xiaomi vendor policy that the qcom + Lineage policy does not define (generated from the stock vendor_sepolicy.cil, see tools/gen_sepolicy_from_cil.py)
BOARD_VENDOR_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/vendor
endif

# Security patch level
VENDOR_SECURITY_PATCH := 2026-08-05

# Verified Boot
BOARD_AVB_ENABLE := true
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3
BOARD_MOVE_GSI_AVB_KEYS_TO_VENDOR_BOOT := true

# Rollback indexes pinned to the STOCK values (read from the OTA's vbmeta/boot/recovery footers): boot 1785888000, recovery 1, vbmeta_system 0, vbmeta 0.
# Using PLATFORM_SECURITY_PATCH_TIMESTAMP could end up below stock's boot index (rejected where rollback is enforced) or ratchet the others above stock
# (making a return to stock impossible). Revisit when moving to a patch level newer than 2026-08-05.
BOARD_AVB_RECOVERY_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_RECOVERY_ALGORITHM := SHA256_RSA4096
BOARD_AVB_RECOVERY_ROLLBACK_INDEX := 1
BOARD_AVB_RECOVERY_ROLLBACK_INDEX_LOCATION := 1

BOARD_AVB_VBMETA_SYSTEM := system system_ext product
BOARD_AVB_VBMETA_SYSTEM_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_VBMETA_SYSTEM_ALGORITHM := SHA256_RSA4096
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX := 0
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX_LOCATION := 2

BOARD_AVB_BOOT_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_BOOT_ALGORITHM := SHA256_RSA4096
BOARD_AVB_BOOT_ROLLBACK_INDEX := 1785888000
BOARD_AVB_BOOT_ROLLBACK_INDEX_LOCATION := 3

# VINTF
DEVICE_MANIFEST_FILE += $(DEVICE_PATH)/vintf/vendor/manifest_malabar.xml

# Stock vendor compatibility matrix (type="device")
DEVICE_MATRIX_FILE := $(DEVICE_PATH)/vintf/compatibility_matrix.xml

ifeq ($(filter twrp_steppe,$(TARGET_PRODUCT)),)
DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += \
    hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml \
    hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml

ODM_MANIFEST_SKUS := hcesim_dsds hcesim_ssss hcesimese_dsds hcesimese_ssss nonfc_dsds nonfc_ssss
$(foreach sku,$(ODM_MANIFEST_SKUS), \
    $(eval ODM_MANIFEST_$(call to-upper,$(sku))_FILES := $(DEVICE_PATH)/vintf/odm/manifest_$(sku).xml))
endif

# Inherit the proprietary files
-include vendor/xiaomi/steppe/BoardConfigVendor.mk
