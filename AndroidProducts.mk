#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/lineage_steppe.mk \
    $(LOCAL_DIR)/twrp_steppe.mk

COMMON_LUNCH_CHOICES := \
    lineage_steppe-user \
    lineage_steppe-userdebug \
    lineage_steppe-eng \
    twrp_steppe-userdebug \
    twrp_steppe-eng
