# LineageOS 22.2 Surya image audit

Read-only structural inspection of the mirrored official 2026-12-14 assets.
This report does not establish compatibility or prove that the custom 5.4.302 kernel boots.

## Artifact inventory
- `boot.img`: `134217728` bytes; magic `Android boot image`; SHA-256 `ed01f17560fc7523cc38e918806f7aaccbfad3edf5a509b82957580b53909106`.
- `dtbo.img`: `25165824` bytes; magic `Android DT table`; SHA-256 `a1f93d2abd0ded5fafb73a3109c3544caf604751cffda63336c3213fffc3cfb4`.
- `vbmeta.img`: `8192` bytes; magic `AVB0`; SHA-256 `b9c18f5c47fba3de778b1a24cf90ca508361928b61fc4446ebb98f73d969168d`.
- Provenance: Build: lineage-22.2-20261214-nightly-surya-signed.zip.

## Android boot image
- Header version: `2`; page size: `4096` bytes; header size: `1660` bytes.
- Kernel: offset `4096`, size `17773756` bytes.
  - SHA-256: `bc6e4d3d9e2a6e216132074dcd1d46b05aca65130b581f42be627b075bd2f2b8`; payload magic: `gzip`.
- Ramdisk: offset `17780736`, size `1708356` bytes.
  - SHA-256: `f948af8fb7d47975b151b9f163df0a09182794b76850c8e1ce515dd42f530c84`; compression/magic: `gzip`.
- Second-stage section: `0` bytes.
- Recovery DTBO: `0` bytes at offset `0`.
- Embedded DTB: `345849` bytes; DTB load address `0x1f00000`; calculated offset `19492864`.
  - SHA-256: `f08547a06eb76a930c1d2bd4453e738329ebfd5418cd74c673a6a2a5139fcb31`; model `Qualcomm Technologies, Inc. SDMMAGPIE SoC`; compatible: `qcom,sdmmagpie`.
- Boot command line: `androidboot.hardware=qcom service_locator.enable=1 lpm_levels.sleep_disabled=1 loop.max_part=7 androidboot.init_fatal_reboot_target=recovery`.

## Ramdisk / initramfs
- Compression: `gzip`; decompressed size: `3706880` bytes.
- Parsed CPIO entries: `15`.
- CPIO path listing:
  - `avb` (directory, 0 bytes).
  - `avb/q-developer-gsi.avbpubkey` (file, 1032 bytes).
  - `avb/r-developer-gsi.avbpubkey` (file, 1032 bytes).
  - `avb/s-developer-gsi.avbpubkey` (file, 1032 bytes).
  - `debug_ramdisk` (directory, 0 bytes).
  - `dev` (directory, 0 bytes).
  - `init` (file, 3695600 bytes).
  - `metadata` (directory, 0 bytes).
  - `mnt` (directory, 0 bytes).
  - `proc` (directory, 0 bytes).
  - `second_stage_resources` (directory, 0 bytes).
  - `sys` (directory, 0 bytes).
  - `system` (directory, 0 bytes).
  - `system/etc` (directory, 0 bytes).
  - `system/etc/fstab.qcom` (file, 6179 bytes).
- CPIO entries under `dev/`: `1`; packaged character/block device nodes: `0`.
- Init/RC/fstab files found: `1`.
  - `system/etc/fstab.qcom`
- Relevant `/dev`, tmpfs/devtmpfs, first-stage, AVB, and encryption lines:
```text
system/etc/fstab.qcom:28: # Android fstab file.
system/etc/fstab.qcom:33: system                                                            /system              ext4    ro,barrier=1,discard                                                                            wait,avb=vbmeta_system,logical,first_stage_mount,avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey
system/etc/fstab.qcom:34: system_ext                                                        /system_ext          ext4    ro,barrier=1,discard                                                                            wait,avb,logical,first_stage_mount
system/etc/fstab.qcom:35: product                                                           /product             ext4    ro,barrier=1,discard                                                                            wait,avb,logical,first_stage_mount
system/etc/fstab.qcom:36: vendor                                                            /vendor              ext4    ro,barrier=1,discard                                                                            wait,avb=vbmeta,logical,first_stage_mount
system/etc/fstab.qcom:37: /dev/block/bootdevice/by-name/cache                               /cache               ext4    nosuid,noatime,nodev,barrier=1                                                                  wait
system/etc/fstab.qcom:38: /dev/block/bootdevice/by-name/boot                                /boot                emmc    defaults                                                                                        defaults
system/etc/fstab.qcom:39: /dev/block/bootdevice/by-name/recovery????  /recovery            emmc    defaults???????????       recoveryonly
system/etc/fstab.qcom:40: /dev/block/by-name/metadata                                       /metadata            ext4    noatime,nosuid,nodev,discard                                                                    wait,formattable,wrappedkey,first_stage_mount
system/etc/fstab.qcom:41: /dev/block/bootdevice/by-name/userdata                            /data                f2fs    noatime,nosuid,nodev,discard,reserve_root=32768,resgid=1065,fsync_mode=nobarrier,inlinecrypt    latemount,wait,check,formattable,fileencryption=ice,wrappedkey,quota,reservedsize=128M,sysfs_path=/sys/devices/platform/soc/1d84000.ufshc,checkpoint=fs
system/etc/fstab.qcom:44: /dev/block/bootdevice/by-name/modem                               /vendor/firmware_mnt vfat    ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337,context=u:object_r:firmware_file:s0    wait
system/etc/fstab.qcom:45: /dev/block/bootdevice/by-name/dsp                                 /vendor/dsp          ext4    ro,nosuid,nodev,barrier=1                                                                       wait
system/etc/fstab.qcom:46: /dev/block/bootdevice/by-name/persist                             /mnt/vendor/persist  ext4    noatime,nosuid,nodev,barrier=1                                                                  wait,check
system/etc/fstab.qcom:47: /dev/block/bootdevice/by-name/bluetooth                           /vendor/bt_firmware  vfat    ro,shortname=lower,uid=1002,gid=3002,dmask=227,fmask=337,context=u:object_r:bt_firmware_file:s0 wait
system/etc/fstab.qcom:53: /dev/block/bootdevice/by-name/misc                                /misc                emmc    defaults                                                                                        defaults
system/etc/fstab.qcom:54: /dev/block/zram0                                                  none                 swap    defaults                                                                                        zramsize=3221225472,max_comp_streams=8
```

## DTBO table
- Header: total size `257091`, header size `32`, entry size `32`, entries `1`, entries offset `32`, page size `4096`, version `0`.
- Header field byte order parsed as `big-endian`.
- Entry `0`: id `0`, rev `0`, custom `[0, 0, 0, 0]`, size `257027`, SHA-256 `a397cff318cf8815572d689ebfaec8e72819ecc1c07c46cfa248ca4a5a7c88c3`; model `IDP`; compatible: `qcom,sdmmagpie-idp`, `qcom,sdmmagpie`, `qcom,idp`.

## AVB vbmeta
- Image size: `8192` bytes; AVB required lib version `1.0`.
- Authentication block: `576` bytes; auxiliary block: `3520` bytes.
- Algorithm: `SHA256_RSA4096`.
- Rollback index: `0`; rollback index location: `0`.
- Flags: `0x3` (HASHTREE_DISABLED, VERIFICATION_DISABLED).
- Release string: `avbtool 1.3.0`.
- Descriptor area: offset `0`, size `2488` within the auxiliary block.
- Descriptor types: `CHAIN_PARTITION` × 1, `HASH` × 2, `HASHTREE` × 1, `PROPERTY` × 6.

## Boot-path interpretation
- The ramdisk's `dev/` directory is empty, but this matches LineageOS 22.2 first-stage init: [`first_stage_init.cpp`](https://github.com/LineageOS/android_system_core/blob/lineage-22.2/init/first_stage_init.cpp) mounts tmpfs on `/dev` and creates the early nodes (`kmsg`, `random`, `urandom`, `ptmx`, and `null`). With `CONFIG_TMPFS=y` in the built kernel, this source path does not establish `CONFIG_DEVTMPFS` as a boot requirement.
- The stock image uses boot header v2, a gzip kernel, an embedded DTB, and a separate DTBO partition. The recorded CI candidate from run `50479941039` carries `Image.gz` plus the custom Surya DTB and leaves DTBO untouched; its boot/overlay compatibility was not tested. The current source instead packages `Image.gz` only and preserves the embedded DTB extracted from the installed boot image. This offline audit does not exercise that repack path or validate the 5.4.302 kernel with a device's installed DTB/DTBO.
- The fstab names `/avb/q-gsi.avbpubkey`, `/avb/r-gsi.avbpubkey`, and `/avb/s-gsi.avbpubkey`, while this ramdisk contains `*-developer-gsi.avbpubkey` files. The supplied `vbmeta.img` has flags `0x3` (hashtree and verification disabled), so this mismatch is not by itself evidence of a boot failure for this exact image. Recheck if the device uses a different, AVB-enforcing build.
- This is an offline structural audit only; no flash or boot test was performed.
