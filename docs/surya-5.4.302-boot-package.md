# Surya 5.4.302 boot-layout package audit

## Status

The user reports that a **5.4.302 Surya test reaches the logo and then reboots
repeatedly**, five times. Termux later showed root via KernelSU
(`context=u:r:ksu:s0`), but pstore was not available in the reported checks and
there were no `ramoops`/`pstore` lines in the current `dmesg`. These observations
do not identify which kernel was active during those checks or diagnose the
failed boots. The root cause remains unknown.

A concrete packaging mismatch was found: the port builds a Surya-specific
`sdmmagpie-surya.dtb`, but the older staged AnyKernel ZIP carried only
`Image.gz`. A DTB candidate was assembled with that `Image.gz` and the custom
DTB, but it reuses the old kernel payload, is not confirmed as the ZIP used in
the user's test, and is not a confirmed fix. The current installer source
verifies the packaged DTB hash and aborts if it cannot extract the existing
header-v2 boot image's embedded DTB. DTBO is never flashed, and the source no
longer pins installation to the audited LineageOS 22.2 2026-12-14 DTBO hash.
That build's selector metadata matches the custom DTB, but overlays from other
ROM builds and the custom DTB have not been runtime-validated. The earlier CI
ZIP from run `50343591741` still contains the old hash gate. New Actions run
`50479941039` rebuilt the package after the gate was removed; it passed package
and checksum validation but is still only a build artifact, not a boot test.
The old `Image.gz` predates the SDE source patch and module-signature config
change. Device compatibility remains unproven.

- Previous staged kernel-only artifact (superseded; do not treat as a fix):
  `artifacts/AnyKernel3-surya-5.4.302-lineage-22.2.zip`
- Previous artifact SHA-256:
  `ffe5b210dfcad27e6cb4d898d62d9cf7575c3c424f751f0be701a20a1c6f75b5`
- Previous DTB candidate (built with the older installer; not the current source
  package): `out/surya-lineage22.2-5.4.302/AnyKernel3-surya-5.4.302-lineage-22.2-dtb-candidate.zip`
- Previous candidate SHA-256:
  `43f974ea240e841f08439c68b16727e868ce04cb6cdee2d3a6fe28c4303186a3`
- Local builder output target (no fresh ZIP is present at this path):
  `artifacts/AnyKernel3-surya-5.4.302-lineage-22.2-dtb-candidate.zip`
- Latest CI artifact: [Actions run `50479941039`](https://github.com/Aghskdhy/android_kernel_xiaomi_sm8350/actions/runs/50479941039),
  [download ZIP](https://github.com/Aghskdhy/android_kernel_xiaomi_sm8350/actions/runs/50479941039/artifacts/17307365043), artifact
  `AnyKernel3-Surya-3fd18459a2c2ce77f54f4515cadd2af7cc1e3bb4`. ZIP SHA-256 is
  `19f30253d3a4886ba7b07a13a635798deec236f59e5786a2278745ba8306a906`; CI
  reports `Image.gz` SHA-256
  `0dd541a706ada119705d961150c8d14d80f1b088d3b38a8213f547d862d3f2e1` and
  Surya DTB SHA-256
  `70cdedbc96c5f0b83e4bcf95209db4bde87a537118d800aa6e212c2e435cb3cd`.
  This build no longer pins installation to one LineageOS DTBO hash. It is a CI
  build artifact, not a verified device boot.

No successful device boot has been confirmed, and the exact ZIP used for the
reported loop has not been tied to a checksum. The candidate is not a confirmed
fix. Do not reuse the withdrawn 4.14.356 ZIP. Pstore was not available in the
reported checks, so there is no pstore record to identify a crash or active
kernel.

## Device-tree boot settings used

Inspected `LineageOS/android_device_xiaomi_surya`, branch `lineage-22.2`,
commit `e5a8a8a42c95d8ad588f261bdc9d60c75ca3b3fd`. Its `BoardConfig.mk` sets:

- `BOARD_KERNEL_IMAGE_NAME := Image.gz`
- `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`
- `BOARD_MKBOOTIMG_ARGS := --header_version 2`
- base `0x00000000`, page size `4096`
- `BOARD_KERNEL_SEPARATED_DTBO := true`
- boot partition size `134217728` bytes; DTBO partition size `25165824` bytes
- kernel config list `surya_defconfig vendor/debugfs.config`

The previous DTB candidate carried `Image.gz` and the built
`sdmmagpie-surya.dtb` (named `dtb` for AnyKernel3). The current installer source
is intended to repack the existing boot image while preserving its header and
ramdisk, replacing the embedded DTB, then write
`/dev/block/bootdevice/by-name/boot` (`IS_SLOT_DEVICE=0`). It aborts before
writing if the extracted boot image has no standalone DTB component. It does
not include or flash `dtbo.img`; DTBO remains a separate partition, with no
LineageOS-build-specific hash gate. The audited 2026-12-14 DTBO has SHA-256
`a1f93d2abd0ded5fafb73a3109c3544caf604751cffda63336c3213fffc3cfb4`, but that
is only one inspected image and does not establish compatibility with other
DTBO versions or prove the custom DTB/DTBO pair boots.

The custom base DTB root reports `qcom,sdmmagpie`, MSM ID 365, and board ID
`0,0`. The single audited DTBO entry reports ID/revision `0,0` and includes
`qcom,sdmmagpie` in its compatible list. This is a metadata-level selector
match only; we have not applied the overlay to the custom DTB or tested the pair
on a device. The earlier staged kernel-only ZIP kept the stock embedded DTB; the
later DTB candidate was intended as a packaging comparison but is not confirmed
as the package used in the user's test.

## Boot-critical config audit

The first boot-focused config audit found `CONFIG_TMPFS` unset. LineageOS 22.2
`init.rc` mounts tmpfs at `/tmp`, `/mnt/vm`, and `/data_mirror`; those mount
calls cannot succeed when tmpfs support is absent (init may continue, but
userspace loses those required temporary filesystems). `surya_defconfig` now
explicitly enables `CONFIG_TMPFS=y` and `CONFIG_TMPFS_POSIX_ACL=y`, matching
the official Surya 4.14 defconfig's ACL setting. Kconfig also enables
`CONFIG_TMPFS_XATTR=y` through the ACL dependency.

The earlier `Image.gz dtbs modules` build completed successfully and MODPOST
processed 189 modules, but that module output predates the latest SDE patch and
the change disabling forced module signatures. A newer Actions run resolved the
updated config and compiled `Image.gz` plus DTBs with those source changes; it
did not rebuild modules and failed later during package validation. The earlier
TMPFS fix closes a concrete early-userspace config gap but does **not** prove
the kernel reaches Android init on hardware.

## Ramdisk, modules, and root audit

- **Ramdisk:** no substitute or dummy ramdisk was fabricated. AnyKernel3
  unpacks/re-packs the current boot image, preserves its ramdisk and header,
  and replaces `Image.gz` plus the embedded Surya DTB in the new candidate.
- **Vendor modules:** the inspected vendor `netmgrd.rc` loads `rmnet_ctl` and
  `rmnet_core` at boot. It can also request `rmnet_shs`, `rmnet_perf`, and
  `rmnet_offload`. No `.ko` files or module load-list files were found in the
  inspected proprietary vendor checkout, and the inspected device tree has no
  `BOARD_VENDOR_KERNEL_MODULES` or `modules.load` declaration. The kernel tree
  has source for `rmnet_core`/`rmnet_ctl`, `rmnet_shs`, and `rmnet_offload`, but
  no matching `rmnet_perf` module target was found.
- **Module signing/build:** `surya_defconfig` now keeps module signature
  verification enabled while leaving `CONFIG_MODULE_SIG_FORCE` unset; this
  avoids rejecting the installed vendor modules solely because their
  signing key is unknown. Permissive loading still taints modules and does not
  establish symbol-version/ABI compatibility. The aggregate
  `make Image.gz dtbs modules` build previously passed MODPOST and produced 189
  unsigned `.ko` files under the kernel output. The `get_hw_version_platform`
  export is supplied by `hwid.ko` (`CONFIG_MI_HARDWARE_ID=m`); a new SM6150
  QDSP6v2 Kconfig entry selects ALSA compressed-offload support, providing
  `snd_compr_use_pause_in_draining` from `vmlinux`; WIL6210 and MSM_11AD are
  disabled because Surya has no 60 GHz 802.11ad adapter and the device-tree
  fragment deliberately keeps `DEBUG_FS` disabled. A separate isolated
  `modules_install` audit signed temporary copies of all 189 modules with the
  build-generated certificate, SHA-256 fingerprint
  `21:4E:B4:7D:08:FE:46:CE:7B:60:09:29:CB:70:DE:BD:6F:41:81:2D:CD:C4:DA:B7:55:CD:F5:E1:69:EF:EB:3E`.
  The earlier all-unsigned result was a false negative in the audit script: it
  expected a NUL after the signature marker, while `sign-file` appends the
  marker ending in a newline. The corrected trailer check found all 189/189
  staged modules signed. The raw output `.ko` files remain unsigned. No depmod
  index was generated in the staging audit, and the device's trusted signer is
  unknown. No `.ko` is in the ZIP; module load order and vendor compatibility
  remain unverified.
- **Vendor RMNET modules:** the inspected `netmgrd.rc` requests `rmnet_ctl` and
  `rmnet_core` at boot and can request `rmnet_shs`, `rmnet_perf`, and
  `rmnet_offload`. This build produced `rmnet_ctl`, `rmnet_core`, `rmnet_shs`,
  and `rmnet_offload`, but no `rmnet_perf.ko`. The inspected proprietary vendor
  checkout contains no prebuilt `.ko` files or module load-list files. The
  `rmnet_shs` and `rmnet_offload` depend on `rmnet_core`; the `netmgrd.rc`
  rules call `modprobe`, so success depends on device-side `modules.dep` and
  those modules being installed. The inspected device tree declares no vendor
  kernel modules. Forced signature enforcement is now disabled in the source
  defconfig, so an unknown vendor signing key will not alone block module
  loading; symbol-version and ABI compatibility remain unverified.
- **KernelSU:** no KernelSU integration was found in the inspected kernel
  source. Replacing the installed kernel would not be expected to retain the
  currently reported KernelSU root.

These runtime compatibility blockers remain unresolved. In particular, the ZIP
must not be described as a complete module/DTBO/ramdisk-matched ROM boot image.

## Build and package validation

- Local kernel source base: `Aghskdhy/android_kernel_xiaomi_sm8350` at
  `b9686a44f5ebd02ed771295695d4c92179e57c31`, built from the current local
  Surya port worktree.
- Configuration: `surya_defconfig` merged with the official
  `vendor/debugfs.config`; `CONFIG_DEBUG_FS` and `CONFIG_PAGE_OWNER` resolve
  unset. Boot-critical built-ins include `BLK_DEV_INITRD`, `TMPFS` with POSIX
  ACL, DM-verity/crypt/default-key, ext4/F2FS, UFS, Binder IPC, SELinux, and
  pstore/ramoops console support. The Actions run confirmed those resolved
  settings and compiled `Image.gz` plus DTBs with the updated SDE and module-
  signature changes; it did not produce a package.
  The Surya config sets `MI_HARDWARE_ID=m` and `SND_SOC_QDSP6V2=m`; Kconfig
  selects `SND_COMPRESS_OFFLOAD=y`, and the non-target `WIL6210`/`MSM_11AD`
  modules are disabled.
- The **earlier local build** used LineageOS Clang r416183b at
  `54220fd601050b350b2af7adc913089ebf0e7aed` and AArch64 GCC 4.9 cross tools
  at `5e030eafe024784a73cdf47e6936ac0dbfc763dc`. This is historical provenance,
  not the current Actions workflow toolchain.
- Kernel release: `5.4.302+`.
- The earlier local boot-config `make Image.gz dtbs modules` build completed
  with 189 `.ko` outputs; MODPOST reported no undefined symbols. Log:
  `out/surya-lineage22.2-5.4.302/build-image-dtbs-modules-boot-config.log`.
  Its SDE connector and `thermal_core.c` warnings are historical; the SDE
  source was subsequently patched and the object compiled with
  `-Werror=sometimes-uninitialized`. The thermal warnings remain outside this
  boot triage. This old build's module outputs are not the ones from the later
  Actions build.
- Actions runs `50330849816` (`dab3a9767dda38b5058ce75bd5c74ce4b05a2425`) and
  `50334007187` (`4e5e75d243ee74b2982755da5ed79b21c84b3181`) compiled
  `Image.gz dtbs`, but package validation failed. The second run's failure
  annotation said the DTB root compatible check did not identify Surya/SDM
  Magpie. The builder now parses FDT structure and root properties directly
  instead of matching decompiled DTS text. This parser passed an offline package
  smoke test using only the DTB extracted from the older 5.4 test artifact; I
  did not flash that archive. Its SHA-256 is
  `eae25809c39a38597b1c799abf71b9f3a4eb41893b6a21ba309e63ae4dccbca7`. The
  exact ZIP used in the reported loops is still unknown, so I cannot rule out
  whether this older archive was involved.
- Earlier Actions run `50343591741` for commit
  `147d235b2cecbca127f95fc7dfee6e51cae5b5c0` succeeded and uploaded the previous
  ZIP, which still has the 2026-12-14 DTBO hash gate. Its ZIP SHA-256 is
  `e5cb4c3273fcd33313778de25602373b52a9e873d5858ad533540bf486cf2472`.
- Current Actions run `50479941039` for commit
  `3fd18459a2c2ce77f54f4515cadd2af7cc1e3bb4` completed the kernel/DTB build,
  package validation, integrity checks, checksum-sidecar check, summary, cache
  save, and artifact upload after removal of the build-specific gate. The CI
  summary reports ZIP SHA-256
  `19f30253d3a4886ba7b07a13a635798deec236f59e5786a2278745ba8306a906`,
  `Image.gz` SHA-256
  `0dd541a706ada119705d961150c8d14d80f1b088d3b38a8213f547d862d3f2e1`, and
  Surya DTB SHA-256
  `70cdedbc96c5f0b83e4bcf95209db4bde87a537118d800aa6e212c2e435cb3cd`. The
  artifact contains `Image.gz`, `dtb`, `anykernel.sh`, `package-info.txt`, the
  AnyKernel updater/META-INF files, `LICENSE`, and bundled tools; GitHub reports
  `19,490,786` bytes. CI archive validation and the checksum sidecar passed.
  This artifact has not been boot-tested.
- `olddefconfig` warns that `IOMMU_DEBUGFS` is selected while the official
  `vendor/debugfs.config` leaves `DEBUG_FS=n`; this did not stop the build.
- Earlier local `Image.gz` SHA-256 (not the Actions build):
  `0f1ff97c142151502cdcf29c19195dad7b3f80a94eca68861e8460a3aa0c7a46`
- Earlier local `sdmmagpie-surya.dtb` SHA-256 (not the Actions build):
  `70cdedbc96c5f0b83e4bcf95209db4bde87a537118d800aa6e212c2e435cb3cd`
- The builder checks `gzip -t`, the DTB FDT header/Surya identifiers, the
  ramoops node/region, pstore kernel settings, archive integrity, and the
  packaged DTB hash. The installer now checks the same packaged DTB hash and
  aborts if it cannot extract the existing header-v2 embedded DTB before
  repacking. It rejects any DTBO or `.ko` payload.
- The GitHub build workflow now merges the official `vendor/debugfs.config`,
  checks the resolved module-signature settings, installs AArch64 GNU cross
  tools, and packages to the artifact path it uploads. It records the Zig
  bundled-Clang toolchain in `package-info.txt` instead of mislabeling it as
  the historical LineageOS Clang build. YAML, shell-block, merge-fragment, and
  synthetic archive/checksum tests pass. The latest successful CI run exposed
  the archive hash and file list in a check annotation. The package has not been
  flashed or boot-tested; this remains an unverified boot candidate.
- The user reports a logo-to-reboot loop on a 5.4.302 Surya test and five
  repeated loops. Termux showed root access, but pstore was not available in
  the reported checks and there were no `ramoops`/`pstore` matches in current
  `dmesg`. The exact ZIP hash used in that test is not confirmed; no successful
  boot is claimed.
