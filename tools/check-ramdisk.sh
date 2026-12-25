#!/usr/bin/env bash
# Run after the build: checks the staged recovery ramdisk for what decryption/touch need.
#   tools/check-ramdisk.sh <out/target/product/steppe/recovery/root>
R="${1:-out/target/product/steppe/recovery/root}"
[ -d "$R" ] || { echo "no staged ramdisk at $R"; exit 0; }
echo "== key files"
for f in vendor/bin/qseecomd vendor/bin/hw/android.hardware.security.keymint-service-qti \
         vendor/bin/hw/android.hardware.gatekeeper-service-qti vendor/bin/hw/android.hardware.weaver vendor/bin/hlosminkdaemon vendor/lib64/libtaautoload.so system/bin/steppe-tee-supervisor.sh system/bin/android.hardware.weaver system/bin/keystore2 system/bin/servicemanager \
         vendor/etc/vintf/manifest.xml vendor/etc/init/qseecomd.rc init.recovery.qcom.rc \
         system/etc/init/zz_steppe.rc system/etc/vintf/manifest.xml system/etc/vintf/manifest/android.system.keystore2-service.xml system/etc/task_profiles.json vendor/etc/permissions/android.hardware.hardware_keystore.xml vendor/etc/ueventd.rc vendor/lib/modules/nt36528_spi.ko system/etc/firmware/novatek_csot_fw.bin system/bin/hw/android.hardware.boot-service.qti.recovery system/lib64/libboot_control_qti.so system/lib64/librecovery_updater.so system/lib64/libion.so system/etc/init/android.hardware.boot-service.qti.recovery.rc vendor/etc/vintf/manifest/boot-service.qti.xml; do
  [ -e "$R/$f" ] && echo "ok       $f" || echo "MISSING  $f"
done
echo "== vendor/etc/vintf"; find "$R/vendor/etc/vintf" -type f 2>/dev/null
echo "== keystore2 rc files (expect exactly one 'critical' removed by our override)"
grep -n "critical\|override" "$R"/system/etc/init/*keystore2*.rc "$R"/system/etc/init/zz_steppe.rc 2>/dev/null
echo "== unresolved DT_NEEDED of the vendor HAL binaries and libs (search: system/lib64 + vendor/lib64 in the ramdisk)"
have() { find "$R/system/lib64" "$R/vendor/lib64" "$R/lib64" -name "$1" 2>/dev/null | grep -q . ; }
for f in "$R"/vendor/bin/qseecomd "$R"/vendor/bin/hw/* "$R"/vendor/lib64/*.so "$R"/vendor/lib64/hw/*.so; do
  [ -f "$f" ] || continue
  readelf -d "$f" 2>/dev/null | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | while read -r n; do
    have "$n" || echo "UNRESOLVED $n  (needed by $(basename "$f"))"
  done
done | sort -u
echo "== dlopen()ed libs named in qseecomd strings (not in DT_NEEDED; 2026-12-01: missing librpmb.so made qseecomd exit 255 'Failed to start listener services')"
if command -v strings >/dev/null && [ -f "$R/vendor/bin/qseecomd" ]; then
  strings -a "$R/vendor/bin/qseecomd" | grep -E '^lib[A-Za-z0-9_.+-]*\.so$' | sort -u | while read -r n; do
    have "$n" || echo "UNRESOLVED $n  (dlopen/strings in qseecomd)"
  done
fi
echo "== done"
