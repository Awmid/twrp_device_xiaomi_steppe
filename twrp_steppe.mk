#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# OrangeFox/TWRP product for the Redmi 17 5G (steppe / steppe_global / 26062RN92G).
# (OrangeFox fox_16.0 still uses the twrp_<device> product name and vendor/twrp/config/common.mk.)
#
#   export FOX_BUILD_DEVICE=steppe
#   source build/envsetup.sh
#   source device/xiaomi/steppe/vendorsetup.sh
#   lunch twrp_steppe-bp2a-eng
#   mka recoveryimage
#
# Used on the OrangeFox branch (git branch fox_16.0-new). lineage_steppe.mk / device.mk
# are not touched by this file, the LineageOS product still builds from this branch.
#

DEVICE_PATH := device/xiaomi/steppe

# AOSP base: TWRP is built on these, not on lineage_steppe.mk
$(call inherit-product, $(SRC_TARGET_DIR)/product/base.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit_only.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# Virtual A/B with compression, the same scheme device.mk uses
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/compression.mk)

# OrangeFox/TWRP common configuration (TW_* handling, recovery packages).
# if-exists: a plain LineageOS checkout does not carry vendor/twrp, and this
# product must not break `lunch` there. Without it the recovery product is not
# buildable - build in the OrangeFox fox_16.0 manifest (tools/fox-build.sh).
$(call inherit-product-if-exists, vendor/twrp/config/common.mk)

# NOTE: steppe-vendor.mk (the ~3000-line ROM blob makefile) is deliberately NOT inherited.
# It pulls ~500 modules from hardware/qcom-caf, vendor/qcom/opensource and friends, none of which
# exist in the OrangeFox manifest, and the recovery does not use them. Everything the recovery
# ramdisk needs is copied below (and later from recovery/root).

# Recovery init script. Stock puts it at the ramdisk root (/init.recovery.qcom.rc, byte-identical to
# rootdir/etc/init.recovery.qcom.rc), which is also where TWRP expects it. Do NOT also add the
# `init.recovery.qcom.rc` prebuilt_etc package: that installs a second copy into /system/etc/init
# and every action would run twice.
PRODUCT_COPY_FILES += \
    device/xiaomi/steppe/rootdir/etc/init.recovery.qcom.rc:recovery/root/init.recovery.qcom.rc

# The rc above runs `insmod /vendor/lib/modules/<x>.ko` for these six modules in `on early-init`
# (the adsp loader chain the stock recovery loads) and `mount_all /vendor/etc/charger_fstab.qcom`.
# In the stock recovery ramdisk both live under /vendor; they are not in vendor_boot's
# modules.load.recovery, so they have to be shipped in the recovery ramdisk.
STEPPE_RECOVERY_MODULES := adsp_loader_dlkm gpr_dlkm q6_notifier_dlkm q6_pdr_dlkm snd_event_dlkm spf_core_dlkm
# touch chain (see recovery/root/system/etc/init/zz_steppe.rc): lct_tp + xiaomi_tp + nt36528_spi
STEPPE_RECOVERY_MODULES += lct_tp xiaomi_tp nt36528_spi
PRODUCT_COPY_FILES += \
    $(foreach m,$(STEPPE_RECOVERY_MODULES),device/xiaomi/steppe-kernel/modules/vendor_dlkm/$(m).ko:recovery/root/vendor/lib/modules/$(m).ko)
# charger_fstab.qcom (copied from the stock recovery ramdisk) is in recovery/root/vendor/etc/ and is
# picked up by the recovery/root overlay at the bottom of this file.

PRODUCT_RELEASE_NAME := steppe
PRODUCT_DEVICE := steppe
PRODUCT_NAME := twrp_steppe
PRODUCT_BRAND := Redmi
PRODUCT_MODEL := 26062RN92G
PRODUCT_MANUFACTURER := Xiaomi

# API levels, same values as device.mk
PRODUCT_SHIPPING_API_LEVEL := 36
PRODUCT_TARGET_VNDK_VERSION := 36

# Partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Prebuilts in this tree are built for 4K pages; keep the check off like the
# reference TWRP trees do (the GKI image here is 4K, see BoardConfig.mk)
PRODUCT_CHECK_PREBUILT_MAX_PAGE_SIZE := false

# Soong namespaces (rootdir/* modules are in this project's namespace)
PRODUCT_SOONG_NAMESPACES += \
    $(DEVICE_PATH)

# Optional recovery ramdisk overlay (decryption HALs, touch firmware, supervisor, USB gadget).
ifneq ($(wildcard $(DEVICE_PATH)/recovery/root),)
PRODUCT_COPY_FILES += $(call find-copy-subdir-files,*,device/xiaomi/steppe/recovery/root,recovery/root)
endif
