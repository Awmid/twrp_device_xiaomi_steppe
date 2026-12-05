# TWRP for the Redmi 17 5G (`steppe`) — branch `A17 TWRP recovery`

Working notes for the TWRP variant of the `steppe` device tree (LineageOS 24.0 / Android 17,
Snapdragon 4 Gen 5 `SM4850`, platform `malabar`).

> **Branch name.** The branch was requested as `A17 TWRP recovery`. Git refuses spaces in ref
> names (`git check-ref-format` → `fatal: 'A17 TWRP recovery' is not a valid branch name`),
> so the branch is **`A17-TWRP-recovery`**. It is the same name with the spaces replaced by
> dashes.

> **Status: nothing has been built or flashed.** Every change below was made from the stock
> dump (`steppe_a17_dump`, `OS4.0.6.0.XAVMIXM`), the AOSP build rules and the current TWRP
> reference trees. There is no compiled `recovery.img` and no runtime evidence of any kind.
> Treat every "done" here as "done on paper" — exactly like the main `README.md`.

---

## 1. What this branch is

`lineage-24.0` stays a LineageOS device tree. This branch adds the pieces needed to build
**TWRP** from the same tree:

| Lunch target | Build command | Result |
|---|---|---|
| `twrp_steppe-eng` (or `-userdebug`) | `mka recoveryimage` | `out/target/product/steppe/recovery.img` (TWRP) |
| `lineage_steppe-userdebug` | `mka` | normal LineageOS ROM, unaffected |

The two other branches (`lineage-24.0`, `lineage-23.2-undone`, plus local `main`/`temp-backup`)
were **not** touched: this branch was created from `lineage-24.0` and every commit landed on
`A17-TWRP-recovery` only.

---

## 2. The stock recovery, verified (this is what the branch has to match)

Checked directly on `recovery.img` / `boot.img` / `vendor_boot.img` from the `OS4.0.6.0.XAVMIXM`
dump:

| Property | Stock value | Why it matters for TWRP |
|---|---|---|
| `recovery.img` size | 104857600 B (100 MiB, `0x6400000`) | matches `BOARD_RECOVERYIMAGE_PARTITION_SIZE` |
| Boot image | Android bootimg, **header version 4**, header size 1584 | `BOARD_MKBOOTIMG_ARGS` already carries `--header_version 4` |
| Kernel in recovery | **kernel_size = 0 (empty)** | the bootloader takes the kernel from `boot`/`vendor_boot` and only the ramdisk from `recovery` |
| Ramdisk | 24302865 B, **lz4-l** | `BOARD_RAMDISK_USE_LZ4 := true` is already correct |
| cmdline | empty | no `skip_initramfs`, no extra args needed |
| Signature | AVBv2 | `BOARD_AVB_ENABLE` + the `BOARD_AVB_RECOVERY_*` keys already set |
| Ramdisk content | `init.recovery.qcom.rc`, empty `init.recovery.hardware.rc`, `system/etc/recovery.fstab`, `miui.factoryreset.{rc,fstab}`, 6 audio `*.ko` in `vendor/lib/modules` | the recovery ramdisk is a normal AOSP recovery ramdisk, so TWRP's own ramdisk fits the same slot |
| Slot layout | `recovery_a` **and** `recovery_b` (`partition-type:recovery_a/b:raw`, `0x6400000` each) | a dedicated recovery partition exists, `BOARD_USES_RECOVERY_AS_BOOT` must stay **unset** |

Other device facts this branch relies on (all from the dump / existing tree):

| Fact | Value | Used by |
|---|---|---|
| Backlight | `/sys/class/backlight/panel0-backlight/brightness` (stock recovery writes 200), `max_brightness` exists | `TW_BRIGHTNESS_PATH`, `TW_DEFAULT_BRIGHTNESS` |
| Touch | Xiaomi `hbtp` stack, `hbtp_input` + `hbtp_vm` device nodes | `TW_INPUT_BLACKLIST := "hbtp_vm"` |
| KeyMint (AIDL) | `vendor/bin/hw/android.hardware.security.keymint-service-qti` (+ `-spu-qti`), libs `libqtikeymint.so`, `libkeymasterdeviceutils.so`, `libkeymasterutils.so` | decryption (not wired into the ramdisk yet, see §7) |
| Gatekeeper | `vendor/bin/hw/android.hardware.gatekeeper-service-qti` | decryption (§7) |
| Weaver / Secure Element | `weaver-service.thales`, `weaver-service-spu-qti`, `secure_element-service-tms` | `TW_INCLUDE_OMAPI` |
| Qualcomm TEE daemon | `vendor/bin/qseecomd` | decryption (§7) |
| Vibrator | `vendor.qti.hardware.vibrator.service` | not configured yet (see §9) |
| `/data` encryption (ROM fstab) | `fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_v0`, `metadata_encryption=aes-256-xts:wrappedkey_v0`, `keydirectory=/metadata/vold/metadata_encryption` | `TW_USE_FSCRYPT_POLICY := 2`, `TW_INCLUDE_FBE_METADATA_DECRYPT` |
| Recovery kernel modules | `BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD` already points at `modules/vendor_boot/modules.load.recovery` (~250 modules) | TWRP's ramdisk gets the display/UFS/touch modules it needs |

Note the `/data` line difference: the **stock recovery fstab** uses the older
`fileencryption=ice,wrappedkey`, while the **stock vendor fstab** (and this tree's
`rootdir/etc/fstab.qcom`) use the newer `…:v2+inlinecrypt_optimized+wrappedkey_v0` +
`metadata_encryption`. The ROM is what actually created the userdata, so the TWRP fstab uses
the ROM string. If decryption misbehaves, that line is the first thing to compare.

---

## 3. What was changed on this branch

### 3.1 `BoardConfig.mk` — new `# TWRP` section

Everything is inside a clearly marked block after `# Recovery`; nothing existing was removed.

| Change | Reason |
|---|---|
| `TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery.fstab` (was `rootdir/etc/fstab.qcom`) | TWRP reads the recovery fstab; the new file carries the partition set it needs (see 3.2). The AOSP **first-stage** fstab installed by `device.mk` stays `rootdir/etc/fstab.qcom` and is untouched. |
| `TARGET_OTA_ASSERT_DEVICE := steppe,steppe_global` | lets recovery/OTA assert the device instead of flashing anything |
| `TW_INCLUDE_CRYPTO`, `TW_INCLUDE_CRYPTO_FBE`, `TW_INCLUDE_FBE_METADATA_DECRYPT`, `TW_USE_FSCRYPT_POLICY := 2` | FBE v2 + metadata encryption, matching the verity of the stock fstab |
| `TW_INCLUDE_OMAPI := true` | stock has a Thales secure element + two weaver HALs |
| `TW_THEME := portrait_hdpi`, `TW_STATUS_ICONS_ALIGN := center` | 1080p-class portrait panel; theme choice only |
| `TW_BRIGHTNESS_PATH`, `TW_MAX_BRIGHTNESS := 2047`, `TW_DEFAULT_BRIGHTNESS := 200`, `TW_SCREEN_BLANK_ON_BOOT` | the stock recovery already writes that exact backlight node with value 200 |
| `TW_INPUT_BLACKLIST := "hbtp_vm"` | hide the Xiaomi virtual-mouse input node, otherwise TWRP's cursor jumps |
| `TW_INCLUDE_REPACKTOOLS`, `TW_INCLUDE_RESETPROP`, `TW_INCLUDE_LIBRESETPROP`, `TW_INCLUDE_LPTOOLS`, `TW_INCLUDE_LPDUMP`, `TW_INCLUDE_7ZA`, `TW_INCLUDE_ZSTD`, `TW_USE_DMCTL` | standard TWRP tools (image repacking, `resetprop`, logical partitions) |
| `TW_INCLUDE_FASTBOOTD := true` | `fastbootd` in recovery (needed for logical partitions) |
| `TW_HAS_EDL_MODE := true`, `TW_EXCLUDE_TWRPAPP := true` | Qualcomm EDL reboot entry; no official TWRP app in this build |
| `RECOVERY_SDCARD_ON_DATA := true`, `BOARD_HAS_LARGE_FILESYSTEM := true`, `TW_INCLUDE_NTFS_3G`, `TW_INCLUDE_FUSE_EXFAT`, `TW_INCLUDE_FUSE_NTFS`, `TARGET_USES_MKE2FS` | internal storage on `/data`, >2 GiB filesystems, NTFS/exFAT sticks, mke2fs for formatting |
| `TARGET_USES_LOGD := true`, `TWRP_INCLUDE_LOGCAT := true` | recovery logs (`/tmp/recovery.log`, logcat) |
| `TARGET_RECOVERY_QCOM_RTC_FIX`, `TW_EXTRA_LANGUAGES`, `TW_USE_SERIALNO_PROPERTY_FOR_DEVICE_ID` | Qualcomm RTC offset, translations, stable device id |
| `TW_DEVICE_VERSION := steppe-A17-0.1` | shown on the TWRP splash |
| `ifneq ($(filter twrp_steppe,$(TARGET_PRODUCT)),)` block: `PLATFORM_VERSION := 99.87.36`, `PLATFORM_SECURITY_PATCH := 2099-12-31`, `BOOT_SECURITY_PATCH := …` | standard TWRP trick so the recovery's declared platform/SPL is never older than the keyblobs on `/metadata` (KeyMint then refuses to unwrap the DEK, `-38`/`-33`). **Guarded by product name** so `lineage_steppe` keeps the real, stock-pinned values. |

Deliberately **not** changed in `BoardConfig.mk`:

* `BOARD_EXCLUDE_KERNEL_FROM_RECOVERY_IMAGE := true` — correct for this device, the stock
  `recovery.img` really has an empty kernel (see §2). AOSP's `build/make/core/Makefile` makes
  `BOARD_RECOVERY_MKBOOTIMG_ARGS` default to `BOARD_MKBOOTIMG_ARGS`, so the recovery image keeps
  `--header_version 4`.
* `AB_OTA_PARTITIONS` — `recovery` and all firmware partitions stay out, as in `README.md`.
* `BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD` — already present, TWRP benefits from it.
* sepolicy, AVB keys/rollback indexes, kernel/DTB/DTBO paths, super partition sizes.

### 3.2 `recovery.fstab` — new file (TWRP recovery fstab)

Structurally the stock `recovery.fstab` (from the stock recovery ramdisk) merged with this tree's
`rootdir/etc/fstab.qcom`:

* every logical partition has an **ext4 + erofs pair** (`system`, `system_ext`, `product`,
  `vendor`, `vendor_dlkm`, `system_dlkm`, `odm`, plus `mi_ext` with `nofail`) — the stock recovery
  list also carried both, and TWRP probes the pair;
* `/cache` on the `rescue` partition (as in the stock recovery fstab), which is where this device
  keeps its cache;
* `/boot`, `/init_boot`, `/vendor_boot`, `/dtbo`, `/recovery`, `/misc` as raw `emmc` entries so
  TWRP can back up / flash them;
* `/metadata` (f2fs) and `/data` (f2fs with the full `fileencryption`/`metadata_encryption` set);
* `persist`, `modem`/`dsp`/`bluetooth`/`qmcs` firmware mounts, `sdcard1` and `usbotg` with
  `voldmanaged` (same device paths as `fstab.qcom`);
* the `avb=`/`slotselect`/`logical` flags are kept as information for TWRP's fstab parser.

### 3.3 `twrp_steppe.mk` — new product

TWRP's product prefix is `twrp_` (the AOSP/Lineage `omni_`-era trees are long gone; the
`platform_manifest_twrp_aosp` README states "device makefile … should use the `twrp` prefix").

* inherits `base.mk`, `core_64_bit_only.mk`, `emulated_storage.mk`;
* inherits `virtual_ab_ota.mk` + `virtual_ab_ota/compression.mk` (same A/B scheme as `device.mk`);
* `inherit-product-if-exists` for `vendor/twrp/config/common.mk` and
  `vendor/xiaomi/steppe/steppe-vendor.mk` — so `lunch` still works in a plain Lineage tree, and the
  product picks up the vendor blobs (display/gralloc, keymint, gatekeeper, weaver, boot HAL) when
  the vendor repo is present;
* `PRODUCT_PACKAGES += init.recovery.qcom.rc` — `device.mk` installs that module for the Lineage
  product; the TWRP product needs its own copy of the line (it is a `prebuilt_etc`, `recovery: true`,
  from `rootdir/Android.bp`);
* device identity (`PRODUCT_NAME := twrp_steppe`, device/brand/model/manufacturer), API levels
  (`PRODUCT_SHIPPING_API_LEVEL := 36`, `PRODUCT_TARGET_VNDK_VERSION := 36`, same as `device.mk`),
  `PRODUCT_USE_DYNAMIC_PARTITIONS := true`, `PRODUCT_SOONG_NAMESPACES += device/xiaomi/steppe`,
  `PRODUCT_CHECK_PREBUILT_MAX_PAGE_SIZE := false` (4K-page prebuilts, same as the reference trees);
* a guarded `find-copy-subdir-files` of `recovery/root` → `recovery/root`, so a ramdisk overlay can
  be dropped in later without touching the makefile again (the directory does not exist yet,
  see §7).

### 3.4 `twrp.dependencies` — new file

Same single dependency as `lineage.dependencies` (`hardware/xiaomi`), named the way TWRP expects.

### 3.5 `AndroidProducts.mk`

`twrp_steppe.mk` is added to `PRODUCT_MAKEFILES`, and `twrp_steppe-userdebug` /
`twrp_steppe-eng` to `COMMON_LUNCH_CHOICES`. Existing Lineage entries are unchanged.

### 3.6 `local_manifests/steppe-twrp.xml` — new file

An **add-on** manifest, used together with the existing `steppe.xml` (which defines the `awmid`
remote and the device/kernel/vendor projects):

* `<remove-project name="LineageOS/android_bootable_recovery" />`;
* `bootable/recovery` ← `TWRP-Test/android_bootable_recovery`, branch `twrp-16.0`;
* `vendor/twrp` ← `TWRP-Test/android_vendor_twrp`, branch `twrp-16.0`.

The file header documents both supported build routes (see §4) and why `twrp-16.0` is used.

### 3.7 `README.md`

One added paragraph pointing at this file. Nothing else in `README.md` was edited.

---

## 4. Building

There is **no Android 17 branch of TWRP yet.** The newest published branches are
`twrp-16.0` (`android16.0.0_r1`) in `TWRP-Test/platform_manifest_twrp_aosp` and
`TWRP-Test/android_vendor_twrp`; there is no `twrp-17`. That is still a reasonable base here
because the stock Android 17 firmware ships an **Android 16 vendor partition** (vendor API 36) and
the same GKI `android16-6.12` kernel branch — TWRP is built against the recovery/vendor side, not
the framework. If/when `twrp-17` appears, switch the branch in
`local_manifests/steppe-twrp.xml`.

### Build route (use this one): TWRP minimal manifest, `twrp-16.0`

The TWRP product no longer inherits the ROM blob makefile and no longer includes the qcom
sepolicy / VINTF / `hardware/*` pieces (they are guarded on `TARGET_PRODUCT` in `BoardConfig.mk`),
so it builds on the small TWRP tree. `tools/twrp-build.sh` does everything and uses the **local**
device/kernel checkouts (the branch is not pushed):

```bash
./tools/twrp-build.sh ~/twrp-src      # repo init/sync twrp-16.0, rsync local trees, lunch, mka recoveryimage
# -> ~/twrp-src/out/target/product/steppe/recovery.img
```

Manual equivalent: `repo init -u https://github.com/TWRP-Test/platform_manifest_twrp_aosp.git -b twrp-16.0`,
sync, put this repo at `device/xiaomi/steppe` and `device_xiaomi_steppe_kernel` at
`device/xiaomi/steppe-kernel`, then `export ALLOW_MISSING_DEPENDENCIES=true`,
`lunch twrp_steppe-<release>-eng` (`<release>` = `trunk_staging` or the build id, see below), `mka recoveryimage`. A TWRP-Test device tree for a sibling Xiaomi SoC
(`YuKongA/twrp_device_xiaomi_sm8850`) builds on exactly this manifest, which is why it is the route.

### Route A (grafting twrp-16.0 `bootable/recovery` onto a Lineage 24.0 / Android 17 tree) — not supported

The earlier version of this file recommended it. It mixes an Android 16 recovery source with
Android 17 platform libraries (libfs_mgr, libvold, minui, ...) and was never tried; do not use it
unless Route B is impossible. `local_manifests/steppe-twrp.xml` is now the Route B manifest.

`ALLOW_MISSING_DEPENDENCIES=true` is the documented TWRP requirement for the minimal manifest;
it is **not** set in `BoardConfig.mk`.

Expected first-build failures (the same list the main `README.md` predicts for a ROM build):
full sepolicy compile, `check_vintf`, EROFS sizes, and possibly missing blob dependencies that the
minimal manifest does not provide.

---

## 5. Flashing (do not flash first)

The device is A/B with a **real** `recovery_a`/`recovery_b` partition, unlocked bootloader,
`anti:1`, and stock rollback indexes pinned in `BoardConfig.mk`.

1. **Back up the stock images first** (the dump already has `recovery.img`, `boot.img`,
   `vendor_boot.img`, `init_boot.img`, `dtbo.img` from `OS4.0.6.0.XAVMIXM`).
2. **Boot, don't flash:**
   ```bash
   fastboot boot recovery.img
   ```
   This works only if the bootloader allows `fastboot boot` (it does on this device's
   `fastboot getvar all` dump; re-check after any firmware update).
3. Only once TWRP boots and can mount everything:
   ```bash
   fastboot flash recovery_a recovery.img
   # recovery_b stays stock on purpose until recovery_a is proven
   ```
4. `recovery` is **not** in `AB_OTA_PARTITIONS`, so a ROM/OTA never overwrites it — that safety
   property is kept on this branch.
5. AVB: the image is signed with AOSP test keys / `--flags 3` (verification disabled) like the rest
   of the tree. `fastboot boot` may still refuse on a locked bootloader; the phone is unlocked.
6. **Never** flash firmware images from a different build (`abl`, `xbl`, `xbl_config`, `modem`…);
   `anti:1` plus the pinned rollback indexes are the safety net.

---

## 6. What the first boot should verify

| Check | Expectation |
|---|---|
| Display | TWRP UI at the native panel resolution, `portrait_hdpi`, no offset |
| Brightness | slider works via `panel0-backlight/brightness` (values 0…2047) |
| Touch | works; the cursor does **not** jump (that would mean `hbtp_vm` needs to stay blacklisted) |
| Partitions | `system`, `vendor`, `product`, `system_ext`, `odm`, `vendor_dlkm`, `system_dlkm` mount (erofs) |
| `/metadata` | mounts (f2fs) |
| `/data` | mounts **decrypted** — this is the hard one, see §7 |
| storage | internal storage (`/data/media`) visible, USB-OTG and microSD visible if present |
| USB | adb + MTP + sideload work, `fastbootd` starts |
| slots | current slot is read; switching slots needs the boot HAL (`boot-service.qti`), see §8 |
| backup | at least boot/vendor_boot/init_boot/dtbo can be backed up |

---

## 7. Decryption — what works today and what is missing

Configured now (build-time only): `TW_INCLUDE_CRYPTO`, `TW_INCLUDE_CRYPTO_FBE`,
`TW_INCLUDE_FBE_METADATA_DECRYPT`, `TW_USE_FSCRYPT_POLICY := 2`, `TW_INCLUDE_OMAPI`, the
platform-version/SPL pinning block, and the `/data` + `/metadata` entries in `recovery.fstab`.

**Still missing, and required for the password/PIN to actually decrypt `/data`:** the recovery
ramdisk has to contain the Qualcomm security stack and its libs. TWRP does not pull vendor blobs
into the recovery ramdisk by itself. The verified paths in this device's vendor repo are:

```
vendor/bin/hw/android.hardware.security.keymint-service-qti    (AIDL KeyMint)
vendor/bin/hw/android.hardware.gatekeeper-service-qti          (AIDL Gatekeeper)
vendor/bin/qseecomd                                           (TEE daemon)
vendor/lib64/libqtikeymint.so
vendor/lib64/libkeymasterdeviceutils.so
vendor/lib64/libkeymasterutils.so
vendor/etc/vintf/manifest/android.hardware.security.keymint4-service-qti.xml
vendor/etc/init/android.hardware.security.keymint-service-qti.rc
```

Recommended next step (mirrors the `sm8650/sm8850` TWRP trees): create a `recovery/root/` overlay
in this repo (the copy is already wired in `twrp_steppe.mk`) with

```
recovery/root/system/bin/qseecomd
recovery/root/system/bin/android.hardware.security.keymint-service-qti
recovery/root/system/bin/android.hardware.gatekeeper-service-qti
recovery/root/system/lib64/libqtikeymint.so …
recovery/root/system/etc/vintf/manifest/*.xml
recovery/root/init.recovery.qcom.rc   # start qseecomd + keymint + gatekeeper on `on init`,
                                      # after /vendor and /metadata are mounted
```

(`vendor/bin`/`vendor/lib64` content goes to `system/bin`/`system/lib64` in the recovery ramdisk,
as the TWRP docs for Android 10+ require.) The binaries' `DT_NEEDED` list has to be satisfied
inside the ramdisk — use `ldcheck`/`readelf -d` on a real build, not guesses.

Notes:

* The 2099 security-patch block exists because the keyblob on `/metadata` was created by an
  Android 17 ROM; a recovery that claims an older SPL gets `keymaster -38`.
* If unwrap still fails, try the legacy `android.hardware.keymaster@4.0-service-qti` blob too —
  `libqtikeymint.so` still links `android.hardware.keymaster@4.0/4.1` (see the vendor `Android.bp`).
* Do **not** enable `BOARD_USES_QCOM_FBE_DECRYPTION` unless `device/qcom/twrp-common`
  (`qcom_decrypt_fbe`) is added to the source tree; with the AIDL KeyMint stack it is not needed
  (the current TWRP reference trees do not set it either).

---

## 8. Boot slots (`bootctrl`)

TWRP can only switch/repair slots through a boot control HAL. Two options, both outside this
tree today:

* the vendored AIDL HAL: `android.hardware.boot-service.qti` (present in
  `vendor_xiaomi_steppe/Android.bp`, `proprietary/vendor/bin/hw/android.hardware.boot-service.qti`),
  wired into the recovery ramdisk the same way as the KeyMint HAL; or
* Lineage's `hardware/qcom-caf/bootctrl` implementation, if it grows a `*.recovery` module for
  `malabar` (its BoardConfig fragment already adds `hardware/qcom-caf/bootctrl` to the Soong
  namespaces).

Until one of them is in the image, flashing goes to the **active** slot only (which is what
`fastboot flash recovery_a` does anyway) and "reboot to other slot" is unavailable.

---

## 9. Known gaps / untested

* **No build, no boot.** Nothing here has been compiled.
* **`TW_MAX_BRIGHTNESS := 2047`** is the usual Xiaomi value; confirm against
  `/sys/class/backlight/panel0-backlight/max_brightness` on the device and adjust.
* **`TW_FRAMERATE`** is not set (the panel refresh rate is unverified); add it if touch feels laggy.
* **Haptics** is not configured. The device uses `vendor.qti.hardware.vibrator.service`; if the
  vibrator is wanted in TWRP, add `TW_SUPPORT_INPUT_AIDL_HAPTICS` (+ `_FQNAME`) once the interface
  name is confirmed from the vendor manifest.
* **`/mi_ext`, `/cache` (rescue) and the firmware mounts** are in `recovery.fstab` but were not
  verified on a running device; they are all `nofail`-able except `/cache`.
* **VINTF/`ro.*` props** inside the recovery ramdisk are TWRP's, not the ROM's — do not be
  surprised by `check_vintf` noise in recovery logs.
* **`recovery/root` does not exist yet** (empty overlay hook only, see §7).
* **`hardware/xiaomi` timing**: `twrp.dependencies`/`local_manifests` keep pulling it; TWRP does
  not need the Java/AIDL parts, only what the blobs link.
* The Lineage product on this branch is expected to still build (no global variables were
  changed); that has not been verified either.

---

## 10. Reference trees used for the TWRP conventions

* `TWRP-Test/platform_manifest_twrp_aosp` (`twrp-16.0`), `TWRP-Test/android_vendor_twrp`
  (`twrp-16.0`) — branch names, `twrp_<device>` product naming, `mka recoveryimage`,
  `ALLOW_MISSING_DEPENDENCIES=true`.
* `TWRP-Test/twrp_device_xiaomi_sm8850` (`twrp-16.0`) — current Xiaomi/Qualcomm TWRP tree:
  `TW_*` set, crypto pins, `recovery.fstab` shape, `device.mk` inherits,
  `PRODUCT_CHECK_PREBUILT_MAX_PAGE_SIZE := false`, `TW_INPUT_BLACKLIST := "hbtp_vm"`,
  `TW_BRIGHTNESS_PATH := "/sys/class/backlight/panel0-backlight/brightness"`.
* `sekaiacg/android_device_xiaomi_fuxi_TWRP` (`android-14`) and
  `JonesqPacMan/android_device_xiaomi_rothko_twrp` (`twrp-14.1_a16`) — `twrp_<device>.mk` layout,
  recovery overlay handling, display/crypto flags.
* `Just-TWRP/android_device_qcom_twrp-common` — why `qcom_decrypt*` is only needed for the older
  `BOARD_USES_QCOM_FBE_DECRYPTION` path.

---

## 11. Commit on this branch

One commit, `A17 TWRP recovery: add the TWRP bits to the steppe tree`, containing:

```
BoardConfig.mk                      TWRP section (crypto/display/tools/fstab/SPL pins)
recovery.fstab                      new, TWRP recovery fstab
twrp_steppe.mk                      new, twrp_steppe product
twrp.dependencies                   new, TWRP dependency file
AndroidProducts.mk                  + twrp_steppe product and lunch choices
local_manifests/steppe-twrp.xml     new, TWRP add-on manifest (recovery-twrp + vendor/twrp)
README-TWRP.md                      this file
README.md                           + one paragraph pointing here
```

`lineage-24.0`, `lineage-23.2-undone`, `main` and `temp-backup` were not modified.

## 12. Review fixes (2026-11-29, second commit)

Found while validating the first commit against the dump and the TWRP minimal manifest:

1. `BoardConfig.mk` had unconditional `include device/qcom/sepolicy_vndr/SEPolicy.mk` and the
   `hardware/qcom-caf` / `hardware/xiaomi` VINTF matrices: hard `make` errors on the TWRP tree.
   Now guarded to the Lineage product; `BoardConfigVendor.mk` include is `-include`.
2. `twrp_steppe.mk` inherited `steppe-vendor.mk` (~500 modules, qcom-caf deps). Removed.
3. `init.recovery.qcom.rc` was installed via the `prebuilt_etc` package into `/system/etc/init`;
   stock and TWRP use the ramdisk root. Now copied to `recovery/root/init.recovery.qcom.rc`.
4. The rc `insmod`s six modules from `/vendor/lib/modules` and mounts
   `/vendor/etc/charger_fstab.qcom`; stock ships both in the recovery ramdisk, the first commit
   shipped neither. Modules are copied from `steppe-kernel/modules/vendor_dlkm`, the fstab from the dump.
5. `recovery.fstab`: removed `avb=` / `avb_keys=` flags (TWRP does not verify; key files are not in the ramdisk).
6. `TARGET_RECOVERY_FSTAB` only points at `recovery.fstab` for `twrp_steppe`; `lineage_steppe` keeps `fstab.qcom`.
7. `twrp.dependencies` emptied; manifest rewritten for the minimal manifest; `tools/twrp-build.sh` added.

## 13. Building on GitHub Actions

`.github/workflows/twrp.yml` builds `recovery.img` on an `ubuntu-22.04` hosted runner (frees disk with the same cleanup commands as `storage-check.yml` on `lineage-24.0`,
adds 12 GB zram swap, runs `tools/twrp-build.sh` with `CI=true`, uploads the artifact
`steppe-twrp-recovery` = `recovery.img` + `build.log` + `out/error.log`).

1. Push the branch: `git push -u origin A17-TWRP-recovery` (the workflow runs on every push to that
   branch; docs-only pushes are ignored).
2. If `Awmid/device_xiaomi_steppe_kernel` is private, add a repo secret `KERNEL_TOKEN` (PAT, read access).
3. Download the artifact from the run page. `workflow_dispatch` (custom manifest branch / kernel ref)
   only shows up in the UI once the workflow file exists on the default branch (`lineage-24.0`).
4. Failed run: read `build.log` / `error.log` in the artifact; the first real errors will be in there.

Hosted-runner limits: 4 vCPU / 16 GB RAM, 6 h job limit. A recovery-only TWRP build should fit; it is untried.

### 13.1 First CI result (2026-11-29)

`repo sync` passed; `lunch twrp_steppe-eng` failed with "Invalid lunch combo ... must be of the form
<product>-<release>-<variant>". Android 16 (twrp-16.0) needs the release in the name, so
`tools/twrp-build.sh` now prints `build/release/release_configs` and tries `trunk_staging`, `bp2a`,
`bp1a`, `ap4a`, `ap3a` in that order (`LUNCH_RELEASE=<x>` overrides). The valid name found is printed as
`lunched: ...` in `build.log`; once known, pin it in the script.

### 13.2 Second CI result (2026-11-29)

Release configs in the tree: `ap2a ap3a ap4a bp1a bp2a` (plus `eng root user userdebug`; there is no
`trunk_staging`). `lunch` then died with `build/envsetup.sh: BUILD_VAR_CACHE_READY: unbound variable`
because `tools/twrp-build.sh` re-enabled `set -u` after sourcing `envsetup.sh`. `set -u` now stays off
after sourcing. Expected lunch name: `twrp_steppe-bp2a-eng` (newest release config present).

## 14. First boot test (2026-11-30, tested by Nocticii-W) and fixes

Result: the CI image boots and goes back to fastboot after a few seconds; no touch.

1. **Back to fastboot.** The built ramdisk's `system/etc/init/keystore2.rc` has `critical window=0`
   (AOSP: reboot to bootloader if keystore2 crashes more than 4 times before `sys.boot_completed`).
   Recovery never sets `sys.boot_completed` and keystore2 cannot run without the KeyMint HAL, so it
   crashes 5 times and init reboots to the bootloader. Fix: `recovery/root/system/etc/init/zz_steppe.rc`
   redefines `keystore2` with `override` and without `critical` (file name sorts after `keystore2.rc`).
2. **No touch.** The touch IC is the Novatek NT36528 (SPI, `nt36528_spi.ko`), which depends on
   `xiaomi_tp` + `lct_tp` (+ `hardware_info`, `miev`, `panel_event_notifier`). The last three are in
   vendor_boot's `modules.load.recovery`; `lct_tp`, `xiaomi_tp` and `nt36528_spi` live in vendor_dlkm,
   which recovery never loads, and the stock recovery has no touch UI so nothing in stock loads them.
   Fix: the three `.ko` are copied into `recovery/root/vendor/lib/modules` (`twrp_steppe.mk`) and
   `insmod`ed in `on init` by `zz_steppe.rc`; `novatek_{csot,truly}_fw.bin` (from the dump's
   `vendor/firmware`) go to `recovery/root/system/etc/firmware` (ueventd firmware dir).
   Not verified on hardware; unproven: the touch panel variant (csot vs truly) and whether the
   firmware is found at probe time. Other touch drivers present in vendor_dlkm (focaltech_fts, goodix_ts + qts)
   were NOT added, there is no evidence this device uses them.

## 15. Second boot test (2026-11-30): decryption, firmware, battery, storage

Result: the image boots and stays up (§14 holds), the Novatek panel works, but there is no
decryption, no battery/charging info and no audio. Causes and fixes, all in one commit:

1. **Decryption never starts.** The log shows `I:Keymaster_Ver::Using keymaster version ''` and
   `Unable to decrypt metadata encryption`; `/metadata` mounts fine (62 MB, 43.4 MB used), so the
   keyblobs are there. There was simply no KeyMint / Gatekeeper / qseecomd in the ramdisk and no
   `/vendor/etc/vintf/manifest*.xml`, so TWRP had no version to decrypt with and keystore2 had no
   HAL (`received signal 6` on repeat). Fix: the QTI security stack (keymint + gatekeeper services,
   `qseecomd`, `libqtikeymint`, `libqtigatekeeper`, `libkeymasterdeviceutils`, `libkeymasterutils`,
   `libQSEEComAPI`, `libdrmfs`, `libminkdescriptor`, `libqcbor`, `libseclog`, `libdiag`, plus their
   rc files) is now in `recovery/root/vendor`, together with a `vintf/manifest.xml` that declares
   the KeyMint 4 / Gatekeeper HALs. `zz_steppe.rc` sets `keymaster_ver=4.0` and orders the starts;
   `TW_FORCE_KEYMASTER_VER := true` keeps TWRP on the 4.x key-blob path.
   `I:Can't probe device /dev/block/sda21` is not a separate bug: blkid cannot read an encrypted
   f2fs superblock, it is what an undecrypted `/data` looks like.
2. **Firmware partitions fail to mount -> no ADSP -> no battery/audio.** `context=u:object_r:`
   `firmware_file:s0` (and the bt/qmcs types) are not defined in recovery's policy, so
   `security_context_str_to_sid()` returns -22 and mount(2) fails with EINVAL even in permissive
   mode. `adsp.mdt` then never loads, `qti_battery_charger` never registers a power supply and
   `init` stalls 5 s on `/sys/class/power_supply/battery`. Fix: no `context=` on the vfat mounts in
   `recovery.fstab` and `charger_fstab.qcom`.
3. **KeyMint version trap.** `PLATFORM_VERSION 99.87.36` / `PLATFORM_SECURITY_PATCH 2099-12-31`
   claim a newer OS than the keyblobs were made with (ROM is Android 17, SPL 2026-08-05), which the
   TA answers with -62/-38 once the HAL is reachable. Fix: `17` / `2026-08-05`.
4. **Fake USB-OTG entries.** TWRP matches `/devices/...` fstab paths on the text before the first
   wildcard, so `*.hsusb*` matched the whole soc bus and the internal UFS showed up as
   `/storage/usbotg-sda-1..21`. The path now anchors on `4e00000.hsusb/4e00000.dwc3`; the two
   `mi_ext` lines are gone (`/mnt/vendor/mi_ext` does not exist on this device) and
   `TW_INPUT_BLACKLIST` names `uinput-goodix`, the node that actually appears.

## 15. Review of the first boot logs and of commits 21d6e01 / 7aa5559 (2026-12-01)

Logs: `Downloads/twrp logs (before latest 2 commits)` (dmesg, recovery.log, getevent) from the image built
from 43fa92c.

**What the logs proved**
- keystore2 fix works: it crashed with signal 6 repeatedly (no KeyMint HAL) and init no longer rebooted.
- Touch works at kernel level: `nt36528_spi` probes (CSOT panel, fw 0x0B), `NVTCapacitiveTouchScreen` is
  `/dev/input/event6` (0..719 x 0..1599), firmware found in /etc/firmware. A second node `uinput-goodix`
  (keys only) exists. Whether the TWRP GUI reacts to touch was not in the logs.
- Decryption failed because there was no KeyMint HAL (keystore2 abort), `/data` (sda21) stays unmounted.
- adsp.mdt failed: the `context=u:object_r:firmware_file:s0` mount of modem_a returned EINVAL (the SELinux
  type does not exist in recovery policy) -> no firmware_mnt -> no battery/audio.
- `mi_ext` logical partition could not be updated by TWRP (harmless).

**Verdict on 21d6e01 (other agent)**: right: shipping qseecomd + keymint + gatekeeper + libs + vintf manifest;
dropping `context=` from the modem/bt/qmcs mounts; anchoring the usbotg path; dropping mi_ext lines;
blacklisting `uinput-goodix`. Wrong or unverifiable, fixed here:
1. `TW_FORCE_KEYMASTER_VER` + `setprop keymaster_ver 4.0` were a no-op. In twrp-16.0 the property is only
   logged (checked in the source). The "version ''" line is not why decryption failed. Removed.
2. Duplicate VINTF: `manifest.xml` and `manifest/android.hardware.security.keymint4-service-qti.xml`
   declared the same HALs twice (libvintf merges both). Fragment removed.
3. `PLATFORM_SECURITY_PATCH := 2026-08-05` is the *vendor* patch. The dump's system patch is `2026-11-01`
   (`ro.build.version.security_patch`), vendor `2026-08-05`. KeyMint binds blobs to the system patch, so it is
   now 2026-11-01. Confirm on the phone (Settings > About). If the phone is on a different build, change both.
4. Library closure of the HAL binaries was not shown. The AIDL interface libs (keymint V4, rkp V3,
   secureclock, sharedsecret, gatekeeper V1), keymaster@4.0/4.1, libgatekeeper, libkeymaster_messages and
   libtinyxml2 are now also shipped from the dump (harmless if TWRP already has them).
   `tools/check-ramdisk.sh` (CI step "Check recovery ramdisk", artifact `ramdisk-check.txt`) lists any
   DT_NEEDED that still cannot be resolved inside the ramdisk.

**7aa5559** (dropping the PLATFORM_VERSION_LAST_STABLE override because cts.mk aborts): wrong in the end — this is
what left `ro.build.version.release=16` and caused the -62 described in §21. The override is back (17) and
`tools/twrp-build.sh` now appends 17 to `cts/tests/tests/os/assets/platform_releases.txt` so cts.mk accepts it.

**Caching**: ccache (CCACHE_DIR=twrp-src/out/.ccache, must be under out/ because the build sandbox mounts $HOME read-only) restored/saved with actions/cache (5 GB), `repo sync --optimized-fetch --fail-fast`.
The source tree itself is not cached (GitHub's 10 GB per-repo cache limit). `cancel-in-progress` is now false
so a push no longer kills a nearly finished build.

**Still open**: weaver (needed only if a PIN/password is set), bootctrl/slot switching, fastbootd untested,
whether the GUI accepts touch, AVB/vbmeta behaviour on `fastboot flash`.

## 16. First successful CI build (2026-12-01)

Build of d5158dc (ccache under out/) finished: recovery.img 100 MiB, error.log empty, 1h17m cold (ccache hit rate 36%
on a cold cache, so the cache saved from this run should speed up the next one). `ramdisk-check.txt`: all key files
present (qseecomd, keymint-service-qti, gatekeeper-service-qti, keystore2, vintf manifest, nt36528_spi.ko, csot fw,
zz_steppe.rc with the keystore2 override). Only unresolved DT_NEEDED: `libion.so` (qseecomd, libkeymasterdeviceutils) and
`libdmabufheap.so` (qseecomd, libQSEEComAPI, libkeymasterdeviceutils): qseecomd would not have started, so decryption
could not work. Fix: the vendor copies from the dump (`vendor/lib64/libion.so`, `libdmabufheap.so`; they only need
liblog/libc++/libc/libm/libdl) are shipped in `recovery/root/vendor/lib64/`. The next ramdisk-check must show no UNRESOLVED lines.

## 17. Third boot test (2026-12-01): services refused to start (rootfs label)

Image of abc4e4b via `fastboot boot`: touch works (NVTCapacitiveTouchScreen, event6), battery shows, system/system_ext/product/
vendor/vendor_dlkm/system_dlkm/odm/cache/metadata mount from the TWRP UI; /data, persist, firmware-mnt, dsp, bst_firmware, qmcs
do not. /data: f2fs magic mismatch on sda21 (still encrypted), `Unable to decrypt metadata encryption`.
Cause (dmesg): `Could not start service: File /vendor/bin/qseecomd (labeled "u:object_r:rootfs:s0") has incorrect label or no
domain transition from u:r:init:s0` for qseecomd, keymint-qti and gatekeeper (at init and again from our `on boot`). So /dev/qseecom never
appears, keystore2 aborts with `Cannot connect to Keymint ... HARDWARE_TYPE_UNAVAILABLE`, nothing can decrypt. Libraries are fine.
Fix: zz_steppe.rc section 4 redefines the three services with `override` + `seclabel u:r:recovery:s0` (like keystore2), user root.
Untested. Not yet understood: persist/firmware-mnt/dsp/qmcs mount failures from the UI (persist did mount ext4 on sdf6 at init and was
then unmounted by TWRP; firmware_mnt was mounted by init from modem_a) -> look again once the HAL stack runs.

## 18. Fourth boot test (2026-12-01): services start now, qseecomd dies on dlopen(librpmb.so)

Image of 24865e6: the `seclabel` fix worked (init: "ignored duplicate definition" for the vendor rc files, our overrides start;
keymint and gatekeeper run). qseecomd opens /dev/smcinvoke fine, then `ListenerMngr: Init dlopen(librpmb.so, RLTD_NOW) is failed ...
library "librpmb.so" not found` -> `Failed to start listener services` -> exit 255, restarted every 5 s. Keymint cannot reach the
TEE, so keystore2 still has no KeyMint and /data stays locked. `/dev/qseecom` does not exist on this SoC (listener transport is
/dev/smcinvoke), so its absence is not a failure signal.
The listener libs are dlopen()ed, so they are not in DT_NEEDED and check-ramdisk missed them. Names taken from `strings qseecomd`:
librpmb, libspl, libqisl, libgpt, libops, libdrmtime, libGPreqcancel (libdrmfs was already there). Shipped from the dump into
recovery/root/vendor/lib64 together with their own deps: libGPreqcancel_svc, libtime_genoff, libdrm (vendor copy),
vendor.qti.hardware.display.config-V7-ndk, android.hardware.common-V2-ndk (system copy). tools/check-ramdisk.sh now also checks the
.so names found in qseecomd's strings. Untested; if qseecomd then fails on a different dlopen/TA load the log names it.

## 19. Fifth boot test (2026-12-01): dlopen fixed, now EACCES on /dev/smcinvoke in the listener process

Image with f7de88e (ramdisk-check clean, incl. the new qseecomd strings check). qseecomd now gets past librpmb (`GP_REQCANCEL: init socket`,
`ListenerMngr: Total listener services to start = 9`), then `SmcInvoke_MinkDescriptor: Failed to open invoke driver, errno = 13`,
`TZCom_getRootEnvObject ret=1`, `Error -1 getting clientEnv`, `listeners registration failed`, exit 255; keymint/keystore2 still
HARDWARE_TYPE_UNAVAILABLE. qseecomd imports setuid/setgid/capset/prctl: it opens /dev/smcinvoke as root (main process, works), then drops
to uid system, and the node is root:root 0600 because recovery has no ueventd rule for it (stock: `/dev/smcinvoke 0660 system drmrpc`).
SELinux is permissive (avc denied permissive=1), so it is DAC, not policy. Fix: recovery/root/vendor/etc/ueventd.rc with the stock rules for
qseecom, qce, smcinvoke, qsee_ipc_irq_spss, qti-smmu-proxy, ion, dma_heap/qcom,*; plus chown/chmod of /dev/smcinvoke and /dev/qseecom at the
top of `on init` in zz_steppe.rc as a fallback. Hypothesis from the imports plus errno 13, not proven; if it still fails, check `ls -lZ /dev/smcinvoke` on the phone.

## 20. Sixth boot test (2026-12-01): qseecomd and keymint run, servicemanager refuses them (VINTF)

Image with 43a23f2: `/dev/smcinvoke` is `crw-rw---- system drmrpc`, qseecomd runs as uid system and stays up, keymint-service-qti stays up
(ps shows both). The EACCES hypothesis was right. /data still locked: keymint reaches "adding keymint service instance" but servicemanager answers
`Could not find android.hardware.security.keymint.IKeyMintDevice/default in the VINTF manifest` (same for IRemotelyProvisionedComponent and
gatekeeper's IGatekeeper/default), so keystore2 has no KeyMint ("Cannot connect to Keymint", HARDWARE_TYPE_UNAVAILABLE) and gatekeeper aborts.
Cause: the recovery servicemanager uses libvintf VintfObjectRecovery, which reads ONLY /system/etc/vintf/manifest.xml and
/system/etc/vintf/manifest/*.xml. Our declarations were only in /vendor/etc/vintf/manifest.xml (which only TWRP's keymaster probe reads).
Fix: fragment recovery/root/system/etc/vintf/manifest/steppe-security.xml (same hals; keep in sync with the vendor manifest).
Also earlier keymint instances logged `Failed to load XML file: /vendor/etc/permissions/android.hardware.hardware_keystore.xml (Error: 3)` ->
`Failed to set KeyMint version: -1000` -> `Configure failed` (abort); shipped that file from the dump (feature version 400).
check-ramdisk.sh key files now include the fragment, the permissions xml and vendor/etc/ueventd.rc. Untested.

## 21. Seventh boot test (2026-12-01): HAL stack healthy, KeyMint rejects the keyblob version (-62)

Image with 63dc5a9 (logs in `/home/ahmad-dbl/Downloads/logs`). The whole stack is up now: `KeyMint: Successfully extracted
version: 400`, keystore2 registers with it and logs `KeyMint device is current version (Some(400))`, gatekeeper runs. Decryption still
fails, but for a completely different reason: `Retrieving key from keymaster` -> `upgrade_keyblob_if_required_with(key_id=None)` ->
`Calling km_op` -> `Binder exception code TRANSACTION_FAILED` -> `read_key failed in mountFstab` -> `Unable to decrypt metadata
encryption`. The TA is refusing the version handshake, not the key itself.

Cause: `getprop ro.build.version.release` is **16** and `release_or_codename` is 17. `build/make/core/sysprop.mk` bakes
`ro.build.version.release` from `PLATFORM_VERSION_LAST_STABLE` (only `release_or_codename` uses `PLATFORM_VERSION`), and KeyMint's
`GetOsVersion()` (system/keymaster/android_keymaster/keymaster_configuration.cpp) reports `release*10000+…` as its blob version. The ROM's
metadata keyblob was written by the Android 17 build (170000), so a 160000 HAL gets `-62 KEY_REQUIRES_UPGRADE`; the follow-up upgrade is
refused too and the DEK never unwraps. Same root cause as the A17 thor tree's `docs/DECRYPT-A17.md`.

Fix (this commit): `PLATFORM_VERSION_LAST_STABLE := 17` next to `PLATFORM_VERSION := 17` in BoardConfig.mk, plus the cts asset patch in
`tools/twrp-build.sh` (cts.mk aborts the build if LTS is absent from that file, and twrp-16.0's copy stops at 16).

Also harmless noise: the empty `keymaster_ver` property (metadata decrypt only logs it) and the missing `/dev/qseecom` (this SoC uses
`/dev/smcinvoke`). The `restart vendor.keymint-qti` left in this build was assumed harmless here; the next boot test (§22) showed it is
what actually broke the decrypt.

Verify after flashing: `getprop ro.build.version.release` must be 17, then `/tmp/recovery.log` should show `Successfully decrypted metadata
encrypted data partition with new block device: '/dev/block/dm-N'` and "User 0 Decrypted Successfully". If -62 still appears, compare
`ro.build.version.security_patch` with the ROM (`2026-11-01`), then look at spblob/weaver (`/data/system_de/0/spblob/.weaver`).

## 22. Eighth boot test (2026-12-01): the version fix works, but `restart` killed KeyMint mid-decrypt

Same image plus 0d1ce9d (logs in `/home/ahmad-dbl/Downloads/logs`). The version fix is confirmed: `ro.build.version.release=17`,
`ro.build.version.release_or_codename=17`, `ro.build.version.sdk=36`, `ro.build.version.security_patch=2026-11-01`. The HAL stack is
healthy again (keymint `Successfully extracted version: 400`, keystore2 `KeyMint device is current version (Some(400))`, `Shared secret
negotiation concluded successfully`, gatekeeper pid 438), and there is no `-62` anywhere: the keyblob version theory was never exercised.

Decryption still failed, with `Binder exception code TRANSACTION_FAILED` (then `Keystore createOperation returned service specific error: 4`,
`decryptWithKeyStoreKey failed`, `read_key failed in mountFstab`, `Unable to decrypt metadata encryption`), because keystore2 was talking to
a **dead** KeyMint binder at the time. Cause is our own `restart vendor.keymint-qti` in `zz_steppe.rc`:

- `[4.459787] init: Sending signal 9 to service 'vendor.keymint-qti' (pid 330) process group...` (from `zz_steppe.rc`, trigger
  `on property:init.svc.vendor.qseecomd=running`), i.e. a perfectly good HAL was SIGKILLed ~4.5 s after boot.
- init only respawned it at `[8.751407] ... pid 499`, after the 5 s `vendor.keymint.retry_timer`.
- TWRP's metadata decrypt ran at uptime 5.69-5.77 s, inside that window. logcat clock offset (~02:11:35 = ~4 s uptime) puts the
  `TRANSACTION_FAILED` at the same moment.

Fix (this commit): drop `restart vendor.keymint-qti` from that trigger; keep `enable`/`start vendor.gatekeeper_default`. `on boot`
already starts keymint, and keymint waits for qseecomd by itself (`KeymasterUtils: ... waited 200 ms for qseecomd`), so the restart was
never needed. Note that `getprop` shows `init.svc.vendor.keymint-qti=running` / `pid 499`, so a post-mortem getprop looks healthy and
hides the dead window; only dmesg timestamps expose it.

Verify after flashing: dmesg must show no `Sending signal 9 to service 'vendor.keymint-qti'`, and `/tmp/recovery.log` should then show
`Successfully decrypted metadata encrypted data partition with new block device: '/dev/block/dm-N'` and "User 0 Decrypted Successfully".
If it still fails, the error text now really does come from the TA, so look for `-62 KEY_REQUIRES_UPGRADE`/`-34` and then at
spblob/weaver (`/data/system_de/0/spblob/.weaver`).

## 23. Ninth boot test (2026-12-01 22:08 logs): metadata keyblob rejected with -8, RPMB node is root-only

Image with 661937f (logs in `/home/ahmad-dbl/Downloads/logs`). Everything from §17-22 holds: `ro.build.version.release=17`, no `Sending signal 9 to
service 'vendor.keymint-qti'`, keymint/gatekeeper/keystore2 up, `Shared secret negotiation concluded successfully`, `KeyMint device is current
version (Some(400))`. TWRP now reaches `Retrieving key from keymaster` / `reading blob_file: /metadata/vold/metadata_encryption/key/keymaster_key_blob`
and keystore2 fails differently from the earlier runs:

    KeymasterUtils: IKMHal_sendCmd failed with rsp_header->status: -8
    keystore2: ... upgrade_keyblob_if_required_with(key_id=None) -> Calling km_op -> Error::Km(INCOMPATIBLE_BLOCK_MODE)
    recovery: keystore2 Keystore createOperation returned service specific error: -8 -> decryptWithKeystoreKey failed -> read_key failed in mountFstab

Immediately before it, in the same millisecond window (logcat 14:06:18.891-.893), qseecomd's RPMB listener fails twice:

    DrmLibRpmb: CMD:258, num_sectors: 34 ... rpmb_ufs: Unable to open /dev/0:0:0:49476 (error no: 13)   (also at boot, 4x)

Cause: qseecomd runs as uid system (`/proc/<pid>/status`: Uid 1000, CapEff 0x1000020000, no CAP_DAC_OVERRIDE), but on the phone
`/dev/0:0:0:49476` (UFS RPMB well-known LUN, bsg char 240:1) is `crw------- root root`. The stock vendor ueventd.rc has
`/dev/0:0:0:49476 0600 system system` (line 118) and `/dev/0:0:0:4 0600 system root` (GPT listener, line 121); our recovery ueventd fragment (§19)
only carried the smcinvoke/qseecom/ion rules, so the RPMB node stayed root-only. Same class of bug as §19 (DAC, not SELinux: avc is permissive=1).
KeyMint's TA cannot read its RPMB-backed state, so begin() on the keyblob fails. -8 is the code the TA returns for that failed begin; it is not
proof that the block mode is wrong, so if the RPMB fix does not change the error, compare TWRP's `decryptWithKeystoreKey` params (GCM, mac 128)
with the key's authorizations before suspecting anything else. Not yet proven end to end.

Fix (this commit): `recovery/root/vendor/etc/ueventd.rc` gets the two stock rules; `zz_steppe.rc` `on init` chowns/chmods both nodes as a fallback
(same pattern as smcinvoke).

Verify after flashing: `adb shell ls -l /dev/0:0:0:49476` must be `system system`, and the log must no longer contain `rpmb_ufs: Unable to open`.
Then `/tmp/recovery.log` should show `Successfully decrypted metadata encrypted data partition`. If the keystore2 -8 persists with RPMB reachable,
next suspects: keymint TA wants `/mnt/vendor/persist` or `/data/vendor/...` listener storage (ssd listener) mounted at that moment, or the
`/dev/ufs-bsg0` node (also root:root 0600; qseecomd logged an avc open on it at boot, stock has no ueventd rule for it).

Note: `README-plan.txt` (kept outside the repo, in `my own device tree repos (steppe)/`) was deleted by accident and has been restored from the
trash; its entries for the seventh to ninth boot tests are in it.

## 24. Tenth step (2026-12-02 00:37 logs of the cb4f0cc image): metadata decrypt works, weaver service missing

Result of §23: the RPMB fix worked. `Successfully decrypted metadata encrypted data partition with new block device: '/dev/block/mapper/userdata'`,
`/data` is mounted (dm-11, f2fs, inlinecrypt) and TWRP now asks for the PIN instead of failing at start. Entering the PIN spins and ends in "wrong password":

    Attempting to unlock the user's LSKF-based SP protector
    Get_Weaver_Data / using weaver / Failed to get weaver service / Failed to decrypt user 0
    servicemanager: Could not find android.hardware.weaver.IWeaver/default in the VINTF manifest

So the password is never checked; "wrong password" is TWRP's generic message for this failure. The ~spinner time is TWRP retrying the HIDL weaver@1.0 lookup every 100 ms.

Cause: nothing in the ramdisk provides IWeaver. On this phone weaver is Xiaomi's MiWeaver: `/odm/bin/hw/android.hardware.weaver` (stock `odm/etc/init/android.hardware.weaver.rc`,
service `miweaver_hal_service`, user system, group system drmrpc; stock `odm/etc/vintf/manifest/android.hardware.weaver.xml` declares IWeaver v2 and
`vendor.xiaomi.hardware.miauthsecretd.ICpaceService/default`). The vendor partition also has Thales/SPU weaver binaries but only MiWeaver is declared and started.
NEEDED: libmisight, libGPTEE_vendor (dlopen()s libGPMTEEC_vendor, which uses libminkdescriptor/libdmabufheap, already shipped), android.hardware.weaver-V2-ndk,
vendor.xiaomi.hardware.miauthsecretd-V1-ndk, libjsoncpp.

Fix (this commit): binary and 6 libs copied from the OS3.0.313 dump into `recovery/root/vendor/{bin/hw,lib64}`; `zz_steppe.rc` section 5 defines `vendor.miweaver`
(seclabel recovery, user root, started once qseecomd is running and on boot); IWeaver v2 and ICpaceService declared in `system/etc/vintf/manifest/steppe-security.xml`
and both vendor manifests; `tools/check-ramdisk.sh` checks the binary. Untested: the weaver TA may still fail to load (look for `miweaver`/`GPTEE`/`TEEC` lines in logcat), and
gatekeeper (it aborted once with "TimedRetryForwarder ... BUSY" before its restart at +5 s, then ran) is the next hop after weaver.

Not explained yet: the TWRP Mount page was empty on this boot. The log has no GUI/list errors; /data, /metadata, /cache are mounted. Only /super is dumped in
the partition listing after "Updating partition details". Needs a screenshot of the page and the previous build's behavior before guessing. Also noted: keystore2 spams
"Waited one second for ISecureElement/eSE1" (StrongBox lookup, ro.boot.hwc=Global so the eSE service is not started); harmless so far.

## 25. Eleventh step (2026-12-02 23:01 logs of the 801cb4c image): back to "unable to decrypt metadata" at start, qseecomd/RPMB race

Symptom: TWRP shows "wrong credential" from the start again. recovery.log: `Unable to decrypt metadata encryption`, `Unable to mount '/data'`.
The weaver part works now: `vendor.miweaver` runs and `Found android.hardware.weaver.IWeaver/default in recovery VINTF manifest` (servicemanager); it was never reached because
metadata decrypt failed first, exactly like the ninth test:

    qseecomd 04:43:42.100  rpmb: Error finding /dev/block/bootdevice (error no: 2)      <- rpmb_init
    ...
    qseecomd 15:00:06.934  rpmb: rpmb read operation on invalid RPMB device!!  (CMD 258, status -1, twice)
    KeymasterUtils: IKMHal_sendCmd failed with rsp_header->status: -8 -> keystore2 INCOMPATIBLE_BLOCK_MODE -> decryptWithKeystoreKey failed

No `rpmb_ufs: Unable to open /dev/0:0:0:49476` this time (the node is `system system` on the phone, so §23 holds), but the RPMB listener never initialised: `vendor/etc/init/qseecomd.rc`
starts qseecomd in `on init` (04:43:42.094) and rpmb_init looks for `/dev/block/bootdevice` at .100; that symlink only exists a few ms later (the `fs` trigger mounts
`/vendor/firmware_mnt` through `/dev/block/bootdevice/by-name` at .119). The cb4f0cc image decrypted fine with the same rpmb code, so this is a timing race, not a regression from the
weaver change (the weaver service starts at .78, long after). It also confirms the -8 from §23 really is "RPMB unusable" (hypothesis in §23 now supported by two independent failures with the same signature).

Fix: our copy of `qseecomd.rc` starts qseecomd in `on fs` after `wait /dev/block/bootdevice 5` instead of `on init`. Verify: no `rpmb: Error finding /dev/block/bootdevice` and no
`invalid RPMB device` in logcat; recovery.log shows `Successfully decrypted metadata encrypted data partition`, then the weaver/gatekeeper path from §24 gets its first real test.
Still open: empty Mount page (§24). Needs a screenshot and the TWRP partition list from a boot where /data decrypts.

## 26. Twelfth step (2026-12-03 01:01 logs of the a989f58 image): metadata decrypt OK, weaver HAL cannot open its TEE session (ret=11)

State: no failure at start any more. `Successfully decrypted metadata encrypted data partition`, /data mounted (dm-11), `vendor.miweaver` registered both AIDL services, TWRP finds IWeaver and calls it.
PIN entry still ends in "wrong password" because the weaver HAL fails inside its own TEE session open, so TWRP gets no key size (`Failed to get weaver key size` -> `Failed to decrypt user 0`):

    authsecret-service: GETCONFIG API ENTRY -> mi_weaver-impl GetSlots
    GPMTEEC: openSession: openSession ret=11 -> TEEC_MTEE_OpenSession failed: 11 -> TEEC_OpenSession failed: 0xffff0000, origin: 2 (4 attempts, 3 ms each)
    mi_weaver-impl: GetSlots acquireSession failed

What was ruled out (live on the phone, 2026-12-03):
* libs/service/VINTF: all fine (service starts, `Found android.hardware.weaver.IWeaver/default in recovery VINTF manifest`).
* The weaver process holds an smcinvoke object fd (`anon_inode:qtee-5`), `/dev/dma_heap/qcom,qseecom-ta` exists, /vendor/firmware_mnt is mounted (sde5).
* /mnt/vendor/persist: TWRP mounts it for 3 ms to read `time/ats_2` (FixupTimeOnBoot) and unmounts it again; qseecomd's GPFS listener then logs `Partition not mounted, retry 0..10`.
  Mounting persist by hand and retrying the PIN gave the identical ret=11 within 3 ms and no qseecomd/DrmLib activity, so persist is NOT the cause of ret=11 (it may still matter later; GPFS wants it mounted).

Not known: what ret=11 means (could be a QTEE app/user error, a Mink error, or errno EAGAIN). The weaver TA is not among the TAs in firmware_mnt/image (the three UUID-named ones there are eSE related), so it is probably inside tz.img.
Weak leads: the weaver binary reads `ro.arch` and `persist.vendor.remoteauth.config`; both are unset in recovery and the dump gives no stock value (set at runtime).
Next: capture ground truth from the booted ROM (not recovery): `getprop | grep -iE "ro.arch|remoteauth|authsecret"`, `logcat -b all | grep -iE "miweaver|GPTEE|GPMTEEC|authsecret"` from boot, and `ls -l /proc/$(pidof android.hardware.weaver)/fd`; then diff against recovery.

Mount page: empty in every boot where /data is mounted but user 0 is not decrypted (3 of 3 such boots), present when metadata decrypt fails. Looks like TWRP state, not a tree bug; revisit once the PIN works.

## 27. Booted-ROM comparison and the next experiment (2026-12-03)

Ahmad ran the checks on the normal ROM (Termux root shell). Stock: `persist.vendor.remoteauth.config=2` (the weaver HAL sets it itself, "Set property MI_AUTHSECRET_PROP to 2", after a successful init, so it is an output, not an input),
`ro.arch` is NOT set on stock either (so that lead is dead), `sys.locksettings.remoteauth.enable=true`. The stock weaver process runs as uid **system** and holds two QTEE objects (`qtee-23` client env, `qtee-30` the open TA session) plus binder,
a socket and trace_marker; no device nodes besides smcinvoke. Its boot logcat was already rotated out, so no stock log of the session open.

Difference left: we run it as root (`user root`) with seclabel recovery. QTEE receives the caller's credentials with an invoke, and a GP TA/app client may restrict who can open a session; keymint/gatekeeper work as root but have their own policy.
Experiment (this commit): `vendor.miweaver` runs as `user system`, `group system drmrpc` like stock. Untested; if ret=11 persists the uid is not it, and the remaining differences are the SELinux label the caller reports and anything the stock init does before the HAL starts
(e.g. properties, the order against the other Xiaomi secure HALs).

## 28. `user system` did not help; kernel trace of the failing call (2026-12-03 15:10, phone in recovery)

`vendor.miweaver` as uid system (confirmed with `ps`) still ends in `openSession ret=11` x4, then `GetSlots acquireSession failed`. So the uid is not the cause.

Kernel trace (mounted tracefs, enabled `smci:*`, triggered with `adb shell twrp decrypt 0000`; that call blocks for minutes, kill the adb process):
`process_invoke_req_handle/_wait` on `qtee-4` (the object the HAL got from smcinvoke), then one `cbo_dispatch_handle` on the HAL's own callback object (`cbo-android.hardwar-3`, op 0xffff) and
`process_invoke_req_ret: ... result=11 ret=0`, 2-3 ms after the request, 4 times. Meaning: the ioctl itself succeeds (ret=0), QTEE answers with a service-level error 11 (Mink Object_ERROR_USERBASE=10 +1, i.e. the first user error of the callee), and no
file/storage listener work happens in between (no qseecomd/DrmLib activity). So QTEE refuses/does not find what the HAL asks for almost immediately; this looks like "the weaver TA/service is not available in TZ" rather than a slow load failure or a missing file.

Userspace credential check (static): libminkdescriptor.so calls only `getuid` (no libselinux, no getcon) so the caller label is not sent from userspace. An outside suggestion was to run the HAL in the stock SELinux domain
`hal_miweaver_default` (stock label `u:object_r:hal_miweaver_default_exec:s0` for android.hardware.weaver). The kernel si_core/smcinvoke driver could in theory forward a label, but nothing seen supports it, so it stays a low-probability fallback, not the next step.

Leads from the stock dump: `vendor/bin/hlosminkdaemon` (service `vendor.minkdaemon`, class early_hal, user system, sockets `ssgtzd` + `hlos_mink_opener`, uses IAppLoader to load TAs listed in `/vendor/etc/ssg/ta_config.json`: rtice, qwes, tzsc, ConnectionSecurity) is not in our ramdisk;
its TA list does not name weaver though. firmware_mnt/image has UUID-named GP TAs plus miriskm, mkeybag, secauth, smplap, mlipay..., none obviously weaver. Unknown which TA/object MiWeaver talks to.
Next: ground truth from the booted ROM right after a PIN unlock (weaver is lazy): `logcat -b all -d | grep -iE "GPMTEEC|GPTEE|minkdaemon|ssgtzd|miweaver|mi_weaver|authsecret|qwes|AppLoader"`,
`ps -AZ | grep -iE "mink|qwes|ssgtz|weaver|auth|tee|qseecom"`, `getprop | grep init.svc | grep -iE "mink|qwes|ssgtz|tee|auth|weaver"`, `ls -lZ /dev/socket | grep -iE "mink|qwes|ssgtz|opener"`; diff against recovery.

## 29. Booted-ROM comparison after PIN unlock (2026-12-03 23:14) and the hlosminkdaemon experiment

Stock facts from Ahmad's Termux root shell: weaver runs in `u:r:hal_miweaver_default:s0` (uid system); qseecomd in `u:r:tee:s0`; `hlosminkdaemon` (`vendor_hlosminkdaemon`), `qwesd` and `miweaver_hal_service` all running
(`init.svc.vendor.minkdaemon`, `init.svc.vendor.qwesd`, `init.svc.miweaver_hal_service`); sockets `/dev/socket/hlos_mink_opener` (system:system) and `/dev/socket/ssgtzd` (system:vendor_ssgtzd). Start order by pid: qseecomd 528, minkdaemon 639, weaver 1580, qwesd 1816.
The stock logcat had no GPTEE/GPMTEEC lines at all: on a user build the HAL's D-level logs are dropped, so a successful session leaves no trace; this comparison is therefore by process/service list only.

Difference worth testing: the recovery has no hlosminkdaemon (nor qwesd). Static facts: it uses IAppLoader to load TAs (`Load app %s succeeded`), reads `/vendor/etc/ssg/ta_config.json`, serves the Mink opener sockets and holds `CRegisterTABufferCBO_UID`.
Whether the weaver TA depends on it is a HYPOTHESIS (its TA list names rtice/qwes/tzsc/ConnectionSecurity, not weaver).

Experiment (this commit): ship hlosminkdaemon + its missing libs (libqmi_cci, libqmi_encdec, libqmi_csi, libqmi_common_so, libqrtr, libminksocket_vendor, libvmmem) and `vendor/etc/ssg/ta_config.json`;
`zz_steppe.rc` section 6 defines `vendor.minkdaemon` (stock options, numeric gids 2912/3010 because the recovery group file lacks the names, seclabel recovery) and starts it with qseecomd/on boot, before miweaver.
It may idle or fail on QRTR/QMI (no modem in recovery); that alone says nothing. Read: does `vendor.minkdaemon` stay running, and does `openSession ret=11` change?
Not tried and low probability: running the HAL in a custom `hal_miweaver_default` domain (userspace sends no label). Not tried: qwesd.

## 30. hlosminkdaemon test result and the missing libtaautoload.so (2026-12-04)

3d091bd boot (logs 07:25): `vendor.minkdaemon` (pid 424) stays running (futex wait), but GPMTEEC `openSession ret=11` is unchanged (4 retries, 2-3 ms each). So the daemon being up does not fix it.

The daemon log shows why it is only half working: `Autoload feature not supported error dlopen failed: library "libtaautoload.so" not found`. Stock has `vendor/lib64/libtaautoload.so` (deps libminkdescriptor, libjsoncpp, libdmabufheap; exports registerService/deregisterService, implements CRequestTABuffer, reads TA images by UUID, "Failed to open b00 File"). Without it the daemon cannot hand TA binaries to QTEE.
The MiWeaver TA is `image/8AAAF201-2460-0010-AABB-CCDD00000006.mbn` on modem_a (strings: "Mi Weaver Trusted Application", CPaceServer, CPaceLock). It is not in ta_config.json's lists, so autoload by UUID is the likely path.

Change (untested): ship `vendor/lib64/libtaautoload.so`; `tools/check-ramdisk.sh` checks it. Read next boot: `logcat -b all -d | grep -iE "MinkDaemon|autoload"` should show "Autoload is active"; then whether `openSession ret=11` changes.
Other daemon noise (not changed): `_openVMService` connect errno 22, qwesd wakelock errno 13, `/data/vendor/qwes` missing.
Reference-tree survey: see README-plan.txt update 2026-12-04; no TWRP tree here handles TEE-based MiWeaver, none ships libtaautoload.

## 31. "Wrong credentials" before typing anything: TWRP kills the HALs, init respawns them out of order (2026-12-04, logs `Downloads/logs/boot17`)

707141a boot: `MinkDaemon: Autoload is active` (libtaautoload.so loads), but metadata decrypt failed (`decryptWithKeystoreKey failed`, KeyMint -8), so weaver was never called; the autoload hypothesis from section 30 is still untested.

Timeline (dmesg s): `recovery` starts 4.286; real vendor (erofs dm-5) and odm (dm-0) are mounted 4.46-4.50; `lsof` runs and init logs SIGKILL for qseecomd/keymint/gatekeeper/minkdaemon/weaver (TWRP unmounts /vendor/firmware_mnt and kills the holders); TWRP exits 255 at 5.014 and init restarts it at 9.288, which kills the (just respawned) HALs again at ~9.6. Each HAL is respawned by init on its own ~5 s timer: keymint 13.54, qseecomd 14.14. TWRP's decrypt blocked until the keymint binder appeared and called it at ~13.7, 0.4 s before qseecomd was back -> KeyMint -8 -> "wrong credentials". When the order happens to be qseecomd first, decrypt works; that is the nondeterminism seen over several boots.
Mount page: /data not mounted (this failure) lists the partitions; /data mounted but user 0 locked shows an empty list.

Second finding: after the real /vendor is mounted init cannot start `/vendor/bin/hw/android.hardware.weaver` (stock vendor has no such file; weaver lives in odm).

Changes (untested): `zz_steppe.rc` makes `vendor.keymint-qti` `disabled`+`oneshot`; new oneshot `steppe_keymint_start` (`sleep 1; setprop ctl.start vendor.keymint-qti`) is started by the `init.svc.vendor.qseecomd=running` trigger, i.e. keymint only comes up after qseecomd, also after each respawn; `on boot` and the vendor keymint rc no longer start keymint. `vendor.miweaver` now execs `/odm/bin/hw/android.hardware.weaver` (ramdisk ships `odm/bin/hw/android.hardware.weaver`, byte-identical to stock).
Read next boot: no "wrong credentials" before typing; `logcat | grep -E "steppe_keymint|keymint-qti|GPMTEEC|Autoload"`; if /data mounts and a PIN is entered, whether `openSession ret=11` changes.
Possible follow-up if TWRP's kill still hits at a bad moment: stop TWRP killing the HALs (keep them from holding /vendor/firmware_mnt files) or restart the stack once after TWRP's mounts finish.

## 32. Weaver TA opens once persist is mounted (2026-12-05, logs `Downloads/logs/boot18`)

With `libtaautoload.so` (section 30) minkdaemon loads `image/8AAAF201-2460-0010-AABB-CCDD00000006.mbn`, the MiWeaver TA runs, and `ret=11` became `TEEC_OpenSession failed: 0xffff0007` (TEE_ERROR_BAD_STATE from the TA). qseecomd's GPFS listener meanwhile printed `Using GPFS persist mount path ... = /mnt/vendor/persist` followed by `Partition not mounted, retry : N` thousands of times: the TA's secure storage is on persist and nothing mounted it in recovery (TWRP only creates the folder).
Manual test: `mount -t ext4 -o ro,nosuid,nodev,noatime /dev/block/sdf6 /mnt/vendor/persist` in the running recovery, then PIN decrypt worked (reported by Ahmad).
Ramdisk change: `steppe_persist_keeper` in zz_steppe.rc section 7 (mounts persist rw like stock, re-mounts if TWRP unmounts it), started in `on fs`. The tested image did not yet contain the section 31 keymint-ordering change.

## 33. Unlock confirmed; USB drop after unlock (2026-12-05, logs `Downloads/logs/boot20`)

With persist mounted (by hand, read-only) the unlock works: `TEE session opened successfully (attempt 1)`, `Weaver Config: slots=128`, `Miweaver Read Exit with 00000000`, `recovery: Successfully retrieved key`. So `ro` is enough for the success path; `5d4735d` still mounts rw like stock because the TA may write its failure counter on a wrong PIN (untested either way).

USB: about 70 s into the boot TWRP sets `sys.usb.config=none` then `mtp,adb` (after decrypt it enables MTP). The tree has no `init.recovery.usb.rc`, so TWRP's default (legacy `/sys/class/android_usb`, fails on this kernel) runs and nothing re-binds the configfs gadget; adbd is killed and the host sees `USB disconnect`. Not fixed yet. Candidate: configfs `mtp` and `mtp,adb` actions from `twrp-refs/spring_twrp/recovery/root/init.recovery.usb.rc` (or annibale's, which also sets `UDC none` before reconfiguring), with `sys.usb.controller` from `androidboot.usbcontroller=4e00000.dwc3`.
Workaround: replug or toggle Advanced > ADB Sideload after unlocking.
