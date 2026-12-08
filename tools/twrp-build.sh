#!/usr/bin/env bash
# Build the steppe TWRP recovery on the TWRP minimal manifest (twrp-16.0).
# Uses the LOCAL device/kernel checkouts, so nothing has to be pushed first.
#   ./tools/twrp-build.sh [workdir]        default workdir: ~/twrp-src
set -euo pipefail
GH="${GH:-/mnt/data/Documents/GitHub/my own device tree repos (steppe)}"
SRC="${1:-$HOME/twrp-src}"
BRANCH=twrp-16.0

command -v repo >/dev/null || { echo "install 'repo' first (https://source.android.com/docs/setup/download)"; exit 1; }
# (skipped in CI: actions/checkout may leave a detached HEAD)
if [ -z "${CI:-}" ]; then
  [ "$(git -C "$GH/device_xiaomi_steppe" rev-parse --abbrev-ref HEAD)" = "A17-TWRP-recovery" ] \
    || { echo "device_xiaomi_steppe is not on A17-TWRP-recovery"; exit 1; }
fi

mkdir -p "$SRC" && cd "$SRC"
[ -d .repo ] || repo init --depth=1 -u https://github.com/TWRP-Test/platform_manifest_twrp_aosp.git -b "$BRANCH" </dev/null
repo sync -c -j8 --no-tags --no-clone-bundle --optimized-fetch --fail-fast </dev/null

# local trees over the synced ones (the manifest in local_manifests/ is only for the pushed case)
mkdir -p device/xiaomi
rsync -a --delete --exclude .git --exclude .github "$GH/device_xiaomi_steppe/"        device/xiaomi/steppe/
rsync -a --delete --exclude .git --exclude .github "$GH/device_xiaomi_steppe_kernel/" device/xiaomi/steppe-kernel/

# We build an Android 17 recovery on the twrp-16.0 manifest: PLATFORM_VERSION_LAST_STABLE := 17 must equal
# ro.build.version.release or KeyMint refuses the ROM's keyblobs (-62), but build/make/core/cts.mk only
# accepts an LTS that appears in cts/tests/tests/os/assets/platform_releases.txt, which stops at 16.
# Teach the (build-only) asset about 17 before lunch evaluates cts.mk.
CTS_RELEASES=cts/tests/tests/os/assets/platform_releases.txt
if [ -f "$CTS_RELEASES" ] && ! grep -qx 17 "$CTS_RELEASES"; then
  echo 17 >> "$CTS_RELEASES"
  echo "cts: added 17 to $CTS_RELEASES"
fi

# TWRP ships a hard-coded default time zone of US Central (CST6CDT) in data.cpp, with no BoardConfig flag to change it, so
# every user outside the US sees a wrong clock until they open Settings > Time Zone. For a tree other people build, default
# to plain UTC (GMT0, no DST); the setting is still saved per user once they pick their own zone.
DATA_CPP=bootable/recovery/data.cpp
if [ -f "$DATA_CPP" ] && grep -q 'CST6CDT,M3.2.0,M11.1.0' "$DATA_CPP"; then
  sed -i \
    -e 's|persist_\[TW_TIME_ZONE_VAR\] = "CST6CDT,M3.2.0,M11.1.0";|persist_[TW_TIME_ZONE_VAR] = "GMT0";|' \
    -e 's|persist_\[TW_TIME_ZONE_GUISEL\] = "CST6;CDT,M3.2.0,M11.1.0";|persist_[TW_TIME_ZONE_GUISEL] = "GMT0;BST,M3.5.0,M10.5.0";|' \
    "$DATA_CPP"
  grep -n 'TW_TIME_ZONE_VAR\] =\|TW_TIME_ZONE_GUISEL\] =' "$DATA_CPP"
  grep -q 'TW_TIME_ZONE_VAR\] = "GMT0"' "$DATA_CPP" || { echo "time zone default patch did not apply"; exit 1; }
fi

export ALLOW_MISSING_DEPENDENCIES=true
# ccache. The AOSP build runs every compile in an nsjail sandbox where the whole source tree AND $HOME are
# READ-ONLY and only out/ is writable ("ccache: error: Failed to create directory /home/runner/.ccache/tmp:
# Read-only file system" killed the 08a059a build). So the cache MUST live under out/. CI restores/saves
# twrp-src/out/.ccache between runs. Same absolute source path every run => good hit rate.
if command -v ccache >/dev/null && [ "${NO_CCACHE:-0}" != 1 ]; then
  mkdir -p "$SRC/out/.ccache"
  export USE_CCACHE=1 CCACHE_EXEC="$(command -v ccache)" CCACHE_DIR="$SRC/out/.ccache" CCACHE_COMPRESS=1
  ccache -M "${CCACHE_SIZE:-5G}" >/dev/null || true
  ccache -z >/dev/null || true
fi
# build/envsetup.sh and lunch read unset variables (BUILD_VAR_CACHE_READY ...): keep `set -u` OFF from here on
set +u
. build/envsetup.sh
# Android 15/16 lunch wants <product>-<release>-<variant>; the legacy <product>-<variant> form is rejected
# ("Invalid lunch combo: twrp_steppe-eng"). Which release configs exist depends on the manifest branch, so
# print them and try the common ones in order (override with LUNCH_RELEASE=...).
echo "release configs available:"; ls build/release/release_configs 2>/dev/null | sed 's/\.textproto$//' | tr '\n' ' '; echo
LUNCHED=
for rel in ${LUNCH_RELEASE:-} trunk_staging bp2a bp1a ap4a ap3a; do
  [ -n "$rel" ] || continue
  if lunch "twrp_steppe-$rel-eng"; then LUNCHED="twrp_steppe-$rel-eng"; break; fi
done
[ -n "$LUNCHED" ] || { echo "no valid lunch combo found, see the release config list above"; exit 1; }
echo "lunched: $LUNCHED"
mka -j"${JOBS:-$(nproc)}" recoveryimage
command -v ccache >/dev/null && ccache -s | head -12 || true
ls -l out/target/product/steppe/recovery.img
echo "Test with:  fastboot boot out/target/product/steppe/recovery.img   (do NOT flash recovery_a first)"
