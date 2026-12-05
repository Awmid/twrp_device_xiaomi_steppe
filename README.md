# twrp_device_xiaomi_steppe

TWRP device tree for the **Redmi 17 5G (`steppe`)**: Snapdragon 4 Gen 5 (`SM4850`, platform `malabar`),
Android 17 firmware (`OS4.0.x`), boot header v4, Virtual A/B with a separate `recovery` partition.

The development branch is `A17-TWRP-recovery`. It was moved here from
[`Awmid/device_xiaomi_steppe`](https://github.com/Awmid/device_xiaomi_steppe), which keeps its own copy of the
branch and the LineageOS 24.0 device tree.

## Status

- Boots, touch works, `/data` (metadata encryption + FBE) unlocks with the real PIN through the Qualcomm
  KeyMint, Gatekeeper and Xiaomi MiWeaver HALs.
- Decryption needs `persist` mounted at `/mnt/vendor/persist` (the weaver TA stores its data there) and
  `libtaautoload.so` for `hlosminkdaemon`; both are in the ramdisk.
- Known issue: USB drops after unlocking because TWRP's default USB rc has no configfs MTP support.
  Replug the cable or toggle ADB Sideload as a workaround.
- The newest ramdisk fixes (persist mount, KeyMint start ordering) are not yet verified on a cold boot.
  Details and logs analysis: [`README-TWRP.md`](README-TWRP.md).

## Build

GitHub Actions workflow **Build TWRP recovery (steppe)** (`.github/workflows/twrp.yml`) builds `recovery.img`
on the `twrp-16.0` minimal manifest from this branch plus `Awmid/device_xiaomi_steppe_kernel` (`lineage-24.0`)
and uploads it as the artifact `steppe-twrp-recovery`. Target: `twrp_steppe-eng`, `mka recoveryimage`.

## Use at your own risk

Test with `fastboot boot recovery.img`. Do not flash `recovery_a/b` until a build has been tested this way.
The bootloader must be unlocked.
