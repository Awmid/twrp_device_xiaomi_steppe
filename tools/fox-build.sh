#!/usr/bin/env bash
# Build the steppe OrangeFox recovery on the OrangeFox Android 16 manifest (fox_16.0).
# Uses the LOCAL device/kernel checkouts, so nothing has to be pushed first.
#   ./tools/fox-build.sh [workdir]         default workdir: ~/fox-src
# Env: GH (parent dir of the device/kernel checkouts), MANIFEST_BRANCH (default fox_16.0),
#      DEVICE_DIR (default twrp_device_xiaomi_steppe), LUNCH_RELEASE, JOBS, NO_CCACHE=1, SKIP_VOLD_CHECK=1.
# NOT guaranteed by this script: the vold check below only reads userspace source. If KeyMint answers -62
# (KEY_REQUIRES_UPGRADE) the upgrade itself still happens inside the TEE and nothing here can see or undo it;
# the real protection is exact-match patch levels (TW_OVERRIDE_SYSTEM_PROPS in BoardConfig.mk).
set -euo pipefail
GH="${GH:-/mnt/data/Documents/GitHub/my own device tree repos (steppe)}"
DEVICE_DIR="${DEVICE_DIR:-twrp_device_xiaomi_steppe}"
if [ ! -d "$GH/$DEVICE_DIR" ] && [ -d "$GH/device_xiaomi_steppe" ]; then
  DEVICE_DIR="device_xiaomi_steppe"
fi
SRC="${1:-$HOME/fox-src}"
BRANCH="${MANIFEST_BRANCH:-fox_16.0}"
MANIFEST_URL="${MANIFEST_URL:-https://gitlab.com/OrangeFox/Manifest.git}"

command -v repo >/dev/null || { echo "install 'repo' first (https://source.android.com/docs/setup/download)"; exit 1; }
# (skipped in CI: actions/checkout may leave a detached HEAD)
if [ -z "${CI:-}" ]; then
  [ "$(git -C "$GH/$DEVICE_DIR" rev-parse --abbrev-ref HEAD)" = "fox_16.0-new" ] \
    || { echo "$DEVICE_DIR is not on fox_16.0-new"; exit 1; }
fi

mkdir -p "$SRC" && cd "$SRC"
# (re-)init when the workdir is new or a branch was asked for explicitly, so MANIFEST_BRANCH also works on a persistent workdir
if [ ! -d .repo ] || [ -n "${MANIFEST_BRANCH:-}" ]; then
  repo init --depth=1 -u "$MANIFEST_URL" -b "$BRANCH" </dev/null
fi
# Undo our build-only CTS tweak (see below) from a previous run on a persistent workdir, so repo sync cannot
# trip over a locally modified tracked file when the manifest bump touches it too.
if [ -d cts ] && git -C cts rev-parse --git-dir >/dev/null 2>&1; then
  git -C cts checkout -- tests/tests/os/assets/platform_releases.txt 2>/dev/null || true
fi
# same for our source patch (tools/fox-patch-override.py)
if [ -d bootable/recovery ] && git -C bootable/recovery rev-parse --git-dir >/dev/null 2>&1; then
  git -C bootable/recovery checkout -- twrp.cpp 2>/dev/null || true
fi
repo sync -c -j"${SYNC_JOBS:-4}" --no-tags --no-clone-bundle --fail-fast </dev/null

# local trees over the synced ones (the manifest in local_manifests/ is only for the pushed case)
mkdir -p device/xiaomi
rsync -a --delete --exclude .git --exclude .github "$GH/$DEVICE_DIR/"                 device/xiaomi/steppe/
rsync -a --delete --exclude .git --exclude .github "$GH/device_xiaomi_steppe_kernel/" device/xiaomi/steppe-kernel/

# KeyMint must see the installed ROM's patch levels before the first decrypt (see the script's header).
python3 device/xiaomi/steppe/tools/fox-patch-override.py bootable/recovery

# Safety check (tools/check-vold-guard.py, comment-aware): recovery must never persist a KeyMint-upgraded
# keyblob, and keystore2 must run on the /tmp copy of persistent.sqlite. OrangeFox fox_16.0 already does both; this
# fails the build if a manifest bump ever changes that. SKIP_VOLD_CHECK=1 skips it.
if [ "${SKIP_VOLD_CHECK:-0}" != 1 ]; then
  command -v python3 >/dev/null || { echo "vold check needs python3 (or SKIP_VOLD_CHECK=1)"; exit 1; }
  python3 device/xiaomi/steppe/tools/check-vold-guard.py system/vold \
    bootable/recovery/etc/init/keystore2.rc \
    device/xiaomi/steppe/recovery/root/system/etc/init/zz_steppe.rc
fi

# We build an Android 17 recovery on the fox_16.0 manifest: PLATFORM_VERSION_LAST_STABLE := 17 must equal
# ro.build.version.release or KeyMint refuses the ROM's keyblobs (-62), but build/make/core/cts.mk only
# accepts an LTS that appears in cts/tests/tests/os/assets/platform_releases.txt, which stops at 16.
# Teach the (build-only) asset about 17 before lunch evaluates cts.mk.
CTS_RELEASES=cts/tests/tests/os/assets/platform_releases.txt
# (cts.mk only does $(findstring 17, <file>); the file ships WITHOUT a trailing newline, so a bare `echo 17 >>`
# would glue it onto the last entry as "99.87.3617". Add the newline first and match whole lines.)
if [ -f "$CTS_RELEASES" ] && ! grep -qx 17 "$CTS_RELEASES"; then
  [ -z "$(tail -c1 "$CTS_RELEASES")" ] || echo >> "$CTS_RELEASES"
  echo 17 >> "$CTS_RELEASES"
  echo "cts: added 17 to $CTS_RELEASES"
fi

export ALLOW_MISSING_DEPENDENCIES=true
# ccache. The AOSP build runs every compile in an nsjail sandbox where the whole source tree AND $HOME are
# READ-ONLY and only out/ is writable ("ccache: error: Failed to create directory /home/runner/.ccache/tmp:
# Read-only file system" killed the 08a059a build). So the cache MUST live under out/. CI restores/saves
# fox-src/out/.ccache between runs. Same absolute source path every run => good hit rate.
if command -v ccache >/dev/null && [ "${NO_CCACHE:-0}" != 1 ]; then
  mkdir -p "$SRC/out/.ccache"
  export USE_CCACHE=1 CCACHE_EXEC="$(command -v ccache)" CCACHE_DIR="$SRC/out/.ccache" CCACHE_COMPRESS=1
  ccache -M "${CCACHE_SIZE:-5G}" >/dev/null || true
  ccache -z >/dev/null || true
fi
# build/envsetup.sh, lunch, and vendor vendorsetup.sh scripts (e.g. OrangeFox's
# device/xiaomi/mondrian/vendorsetup.sh) are NOT written for `set -euo pipefail`:
# mondrian's fox_get_target_device() exits 1 under `set -e` when grep misses.
# Export FOX_BUILD_DEVICE first, and disable -e/-u/pipefail while sourcing them.
export FOX_BUILD_DEVICE=steppe
set +euo pipefail
. build/envsetup.sh
source device/xiaomi/steppe/vendorsetup.sh
df -h / || true
# OrangeFox fox_16.0 still uses the twrp_<device>-<release>-<variant> lunch combo.
# Android 15/16 lunch wants <product>-<release>-<variant>; the legacy <product>-<variant> form is rejected
# ("Invalid lunch combo: twrp_steppe-eng"). Which release configs exist depends on the manifest branch, so
# print them and try the common ones in order (override with LUNCH_RELEASE=...).
echo "release configs available:"; { ls build/release/release_configs 2>/dev/null | sed 's/\.textproto$//' | tr '\n' ' '; } || true; echo
# bp2a first: it is the release config of the proven build, so a manifest bump that adds e.g. trunk_staging
# cannot silently switch us to it. The others are only fallbacks, and falling back is announced below.
LUNCHED=; LUNCHED_REL=
for rel in ${LUNCH_RELEASE:-} bp2a bp1a ap4a ap3a trunk_staging; do
  [ -n "$rel" ] || continue
  if lunch "twrp_steppe-$rel-eng"; then LUNCHED="twrp_steppe-$rel-eng"; LUNCHED_REL=$rel; break; fi
done
[ -n "$LUNCHED" ] || { echo "no valid lunch combo found, see the release config list above"; exit 1; }
echo "lunched: $LUNCHED"
[ "$LUNCHED_REL" = bp2a ] || echo "WARNING: lunched release '$LUNCHED_REL', not bp2a (the proven one) - check the release config list above"
set -eo pipefail
mka -j"${JOBS:-$(nproc)}" recoveryimage
command -v ccache >/dev/null && ccache -s | head -12 || true
ls -l out/target/product/steppe/recovery.img out/target/product/steppe/OrangeFox-*.img out/target/product/steppe/OrangeFox-*.zip 2>/dev/null || true
