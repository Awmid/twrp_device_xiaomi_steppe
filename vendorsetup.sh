#
#	This file is part of the OrangeFox Recovery Project
#	Copyright (C) 2018-2026 The OrangeFox Recovery Project
#
#	OrangeFox is free software: you can redistribute it and/or modify
#	it under the terms of the GNU General Public License as published by
#	the Free Software Foundation, either version 3 of the License, or
#	any later version.
#
#	OrangeFox is distributed in the hope that it will be useful,
#	but WITHOUT ANY WARRANTY; without even the implied warranty of
#	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
#	GNU General Public License for more details.
#
#	This software is released under GPL version 3 or any later version.
#	See <http://www.gnu.org/licenses/>.
#
#	OrangeFox build variables for Redmi 17 5G (steppe / steppe_global / 26062RN92G).
#	Reference: https://wiki.orangefox.tech/dev/building
#	           https://wiki.orangefox.tech/dev/build_vars
#
#	NOTE: Do NOT move FOX_* variables into BoardConfig.mk — OrangeFox does
#	not process them properly in .mk files. Source this script (or let
#	build/envsetup.sh pick it up) in bash before calling lunch/mka.
#

FDEVICE="steppe"

fox_get_target_device() {
	local chkdev
	chkdev=$(echo "${BASH_SOURCE:-}" | grep -w "$FDEVICE" || true)
	if [ -n "$chkdev" ]; then
		FOX_BUILD_DEVICE="$FDEVICE"
	else
		chkdev=$(set | grep BASH_ARGV | grep -w "$FDEVICE" || true)
		[ -n "$chkdev" ] && FOX_BUILD_DEVICE="$FDEVICE"
	fi
}

if [ -z "${1:-}" ] && [ -z "${FOX_BUILD_DEVICE:-}" ]; then
	fox_get_target_device
fi

if [ "${1:-}" = "$FDEVICE" ] || [ "${FOX_BUILD_DEVICE:-}" = "$FDEVICE" ]; then
	# Target device identification
	export FOX_BUILD_DEVICE="$FDEVICE"
	export FOX_TARGET_DEVICES="steppe,steppe_global"
	export TARGET_ARCH="arm64"

	# Build metadata / versioning (FOX_VERSION is obsolete in R11.3+ / R12.0; use numbers only)
	export FOX_BUILD_TYPE="Unofficial"
	export FOX_VARIANT="default"
	export FOX_MAINTAINER_PATCH_VERSION="1"

	# Partition / A-B layout: Virtual A/B with dedicated recovery_a/recovery_b partition
	# (Setting FOX_VIRTUAL_AB_DEVICE=1 also auto-enables FOX_AB_DEVICE and FOX_VANILLA_BUILD.)
	# Do NOT set OF_PATCH_AVB20=1 (A-only devices only; ignored on A/B and VAB).
	export FOX_AB_DEVICE=1
	export FOX_VIRTUAL_AB_DEVICE=1
	export OF_AB_DEVICE_WITH_RECOVERY_PARTITION=1

	# Display geometry: 720x1600 LCD (20:9 aspect ratio -> 20 * 120 = 2400), cutout + rounded corners
	# Tune OF_STATUS_H / OF_STATUS_INDENT_* on hardware if the status bar clips the cutout or corners.
	export OF_SCREEN_H=2400
	export OF_STATUS_H=96
	export OF_STATUS_INDENT_LEFT=48
	export OF_STATUS_INDENT_RIGHT=48
	export OF_HIDE_NOTCH=0
	export OF_CLOCK_POS=1
	export OF_ALLOW_DISABLE_NAVBAR=0
	# Recommended by the OrangeFox wiki for 720p displays
	export OF_USE_LOCKSCREEN_BUTTON=1

	# Quick backup defaults (every path below is present in recovery.fstab)
	export OF_QUICK_BACKUP_LIST="/boot;/init_boot;/vendor_boot;/dtbo;/recovery;/data;"

	# Dynamic partition tools (external/lptools is included in the fox_16.0 manifest)
	export OF_ENABLE_LPTOOLS=1
	export OF_USE_DMCTL=1
	# created at boot by steppe-torch-init.sh (link to the camera driver's torch node)
	export OF_FL_PATH1="/dev/steppe_torch"

	# Shell & extra binaries (steppe has a 100 MiB recovery partition)
	export FOX_USE_BASH_SHELL=1
	export FOX_ASH_IS_BASH=1
	export FOX_REPLACE_TOOLBOX_GETPROP=1
	export FOX_USE_TAR_BINARY=1
	export FOX_USE_SED_BINARY=1
	export FOX_USE_DATE_BINARY=1
	export FOX_USE_ZSTD_BINARY=1
	export FOX_USE_LZ4_BINARY=1
	export FOX_ENABLE_APP_MANAGER=1
	# NOTE: Do NOT set FOX_USE_NANO_EDITOR=1 — fox_16.0 orangefox.mk treats it as a build error
	# because nano is built from source by default (use FOX_EXCLUDE_NANO_EDITOR=1 only to remove it).

	# Kernel / decryption notes:
	# - Uncomment OF_FORCE_PREBUILT_KERNEL=1 only if the build hits "NO KERNEL CONFIG"
	#   (steppe uses BOARD_EXCLUDE_KERNEL_FROM_RECOVERY_IMAGE := true).
	# export OF_FORCE_PREBUILT_KERNEL=1
	# - Do NOT set OF_DEFAULT_KEYMASTER_VERSION: steppe uses AIDL KeyMint v4 (not HIDL keymaster)
	#   and TW_OVERRIDE_SYSTEM_PROPS in BoardConfig.mk dynamically matches the installed ROM's patch levels.
	# - Uncomment only if the recovery image ever exceeds the 100 MiB partition limit:
	# export OF_USE_LZMA_COMPRESSION=1
	# export FOX_DRASTIC_SIZE_REDUCTION=1
else
	if [ -z "${FOX_BUILD_DEVICE:-}" ] && [ -z "${BASH_SOURCE:-}" ]; then
		echo "I: This script requires bash. Not processing the $FDEVICE $(basename "$0")"
	fi
fi
