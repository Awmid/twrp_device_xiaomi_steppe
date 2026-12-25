# TWRP recovery for steppe (`twrp-16.0`)

This repo also holds OrangeFox, on the [`fox_16.0-new`](https://github.com/Awmid/twrp_device_xiaomi_steppe/tree/fox_16.0-new) branch.

TWRP device tree for the **Redmi 17 5G (`steppe`)**: Snapdragon 4 Gen 5 (`SM4850`, platform `malabar`),
Android 17 firmware (currently OS4.0.6, might be updated regularly with updates), boot header v4, Virtual A/B with a separate `recovery` partition.
Built from the TWRP `twrp-16.0` minimal manifest.

## Supported devices
1. Redmi 17 5G
2. POCO M8x 5G
3. Redmi M100

*NB: I tested the tree on my Redmi 17 5G (model 26062RN92G) only for now, but it should work cleanly for all of these.*

## Status
Tested on the Redmi 17 5G with stock OS4.0.6 (November 2026 security patch):

- Boots, touch, display, brightness and battery status work
- **`/data` decryption**
- **Backup and restore of Data**
- Backup/restore of boot-type partitions (e.g. `init_boot`) and `fastbootd` work
- `adb sideload` and installing zips from inside TWRP work
- MTP file transfer works together with adb 

Not tested yet (reports welcome):
- Other devices from the list above, other OS builds than OS4.0.6 / November 2026, GSIs and custom ROMs, but they should work cleanly, report if otherwise

Known issues, all minor:
- recovery log is full of harmless `q6 state is down` lines
- `Invalid encryption mode ...` appears while backing up or restoring Data; it is harmless
- The `twrp decrypt` command line is unreliable, use the on-screen PIN prompt
- Do not use **Format Data** right after installing an OTA, wait until Android has booted once and the update has finished merging

## How decryption stays compatible with your OS
Keystore/KeyMint binds your keys to the OS release and the security patch levels of the installed system, so the recovery
has to report exactly those. Instead of hard-coding one build, `TW_OVERRIDE_SYSTEM_PROPS` reads `ro.build.version.release`,
`ro.build.version.release_or_codename`, `ro.build.version.security_patch` (from `/system/build.prop`) and
`ro.vendor.build.security_patch` (from `/vendor/build.prop`) at boot, before the security services start; the values baked into
`BoardConfig.mk` (17, 2026-11-01) are only a fallback. TWRP never writes upgraded KeyMint blobs back to your data, and
`tools/check-vold-guard.py` fails the build if a future TWRP manifest ever changes that.

## Installing
Back up first (`boot`, `vendor_boot`, `init_boot`, `dtbo`, `recovery`, `vbmeta`) and flash the stock firmware the tree was built against (currently 4.0.6) for full compatibility. 


Flash the image. Check your active slot first:

```bash
adb reboot bootloader
fastboot getvar current-slot
fastboot flash recovery_a recovery.img
```
*(replace `recovery_a` with `recovery_b` if your active slot is B)*. Flash only the active slot first to make sure it works for your device, you can flash both slots afterwards.

## Reporting problems
Send `/tmp/recovery.log` (TWRP: Advanced > Copy Log, or `adb pull /tmp/recovery.log`) plus your OS version and security patch.
For unlock problems also send `adb logcat -d` taken right after the failed unlock. The four `Overriding ro....` lines near the top
of the log tell me which patch levels the recovery used.

## Contribution
Nocticii-W for testing

