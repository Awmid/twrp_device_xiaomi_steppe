#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# TWRP product for the Redmi 17 5G (steppe / steppe_global / 26062RN92G).
#
#   . build/envsetup.sh
#   lunch twrp_steppe-eng
#   mka recoveryimage
#
# Only used on the "A17 TWRP recovery" branch (git branch A17-TWRP-recovery);
# read README-TWRP.md before building. lineage_steppe.mk / device.mk are not
# touched by this file, the LineageOS product still builds from this branch.
#

DEVICE_PATH := device/xiaomi/steppe

# AOSP base: TWRP is built on these, not on lineage_steppe.mk
$(call inherit-product, $(SRC_TARGET_DIR)/product/base.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit_only.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# Virtual A/B with compression, the same scheme device.mk uses
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/compression.mk)

# TWRP's own configuration (TW_* handling, recovery packages).
# if-exists: a plain LineageOS checkout does not carry vendor/twrp, and this
# product must not break `lunch` there. Without it the TWRP product is not
# buildable - sync vendor/twrp from local_manifests/steppe-twrp.xml.
$(call inherit-product-if-exists, vendor/twrp/config/common.mk)

# Vendor blobs: display/gralloc stack plus the keymint / gatekeeper / weaver /
# boot HALs the recovery ramdisk needs. if-exists for the same reason.
$(call inherit-product-if-exists, vendor/xiaomi/steppe/steppe-vendor.mk)

# Recovery init script from rootdir/Android.bp (prebuilt_etc, recovery: true).
# device.mk installs it for the Lineage product; the TWRP product needs its
# own copy of that list.
PRODUCT_PACKAGES += \
    init.recovery.qcom.rc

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

# Optional recovery ramdisk overlay. Empty today: the decryption HALs
# (qseecomd, keymint, gatekeeper, weaver) still have to be added here, see
# README-TWRP.md "Decryption".
ifneq ($(wildcard $(DEVICE_PATH)/recovery/root),)
PRODUCT_COPY_FILES += $(call find-copy-subdir-files,*,device/xiaomi/steppe/recovery/root,recovery/root)
endif
