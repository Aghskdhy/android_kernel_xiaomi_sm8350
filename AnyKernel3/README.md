# AnyKernel3 for Xiaomi Surya/Karna

This directory contains a device-specific AnyKernel3 installer for the Surya/Karna
family. The AnyKernel3 framework and binary tools are vendored from
[`osm0sis/AnyKernel3`](https://github.com/osm0sis/AnyKernel3), pinned at commit
`41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`. The upstream `LICENSE` is retained.

## What the installer writes

- Replaces the kernel in the existing, non-slot `boot` partition at
  `/dev/block/bootdevice/by-name/boot`.
- Replaces only the kernel with the built `Image.gz`; it does not ship a DTB.
  AnyKernel extracts and preserves the embedded DTB from the device's existing
  header-v2 boot image, along with the ramdisk and boot-header format. It aborts
  if the existing DTB cannot be extracted.
- Leaves the separate `dtbo` partition untouched and does not install kernel
  modules. There is no LineageOS-build-specific DTBO hash gate. Preserving the
  installed DTB/DTBO pair avoids replacing one side with an unverified build;
  compatibility of the new kernel with that pair remains untested.

The device check accepts `surya` and `karna`, matching the device tree's OTA
assert list. Do not bypass the check on another device. Creating this zip only
packages the kernel; it does not validate the target's ICE, KeyMint, or fscrypt
compatibility.

## Build the flashable zip

Build the kernel with the Surya configuration and the toolchain/options intended
for the device. The build output must contain `Image.gz` and the validated
Surya DTB. The DTB is checked as a build-tree source artifact but is not
packaged or flashed:

```text
arch/arm64/boot/Image.gz
arch/arm64/boot/dts/vendor/qcom/sdmmagpie-surya.dtb
```

Then run:

```sh
scripts/build-anykernel3.sh /path/to/kernel-out
```

The default output is
`artifacts/AnyKernel3-surya-5.4.302-lineage-22.2-kernel-only.zip`. An
alternate output path can be supplied as the second argument:

```sh
scripts/build-anykernel3.sh /path/to/kernel-out /path/to/output.zip
```

The CI workflow uses the Clang prebuilt pinned by the LineageOS 22.2 manifest:
AOSP `android-15.0.0_r32`, `clang-r522817` (18.0.1), mirror commit
`96266255abde668f1bf100bf2c47363b96b7a21e`. The script validates the 5.4.302
release, boot-critical config, pstore/ramoops settings and reservation, gzip
payload, and built Surya DTB, then assembles a temporary package and writes a
SHA-256 sidecar. The ZIP contains only the new
`Image.gz` plus installer files: it omits the build-tree DTB so AnyKernel keeps
the DTB extracted from the installed boot image. The installer does not write
DTBO or require a particular LineageOS build/hash. This is a kernel-only
repack, not proof that the new kernel is compatible with every installed DTB,
DTBO, or vendor module set. The script records these conditions in
`package-info.txt`. The README is for developers and is not included in the
installer ZIP.

## Kernel logging and diagnostics

The Surya config keeps timestamped/caller-tagged printk output, a 256 KiB base
kernel log buffer plus the configured per-CPU contribution, dynamic debug,
function tracing, and pstore/ramoops. Dynamic-debug callsites are compiled in
but **are not enabled globally at boot**. The default console/message log
levels are retained; this avoids turning every `pr_debug()` and `dev_dbg()` into
boot-time output. Android `logcat` is userspace logging and is separate from
these kernel logs.

The DTB source defines a 4 MiB ramoops area: 2 MiB for four 512 KiB dmesg
records, 512 KiB for kernel console output, 1 MiB for pmsg, and 512 KiB for
persistent ftrace. This is only a build-time declaration. After the user's
reported reboot loops, pstore was not available in the reported checks and no
`ramoops`/`pstore` lines appeared in the current `dmesg`; there is no crash log
to identify which kernel was active or diagnose the failed boots. Termux showed
root context `u:r:ksu:s0`, while this source has no KernelSU integration. The
reason for that context is unproven.

The earlier CI ZIP from [run 50343591741](https://github.com/Aghskdhy/android_kernel_xiaomi_sm8350/actions/runs/50343591741)
remains an AnyKernel3 installer that replaces `Image.gz` and the embedded
Surya DTB, preserves the installed ramdisk and boot header, and leaves the
separate `dtbo` partition untouched. **That old ZIP still has the removed
2026-12-14 DTBO hash gate** (SHA-256
`e5cb4c3273fcd33313778de25602373b52a9e873d5858ad533540bf486cf2472`).

The latest available CI ZIP before the kernel-only change is
[run 50479941039](https://github.com/Aghskdhy/android_kernel_xiaomi_sm8350/actions/runs/50479941039),
[download artifact](https://github.com/Aghskdhy/android_kernel_xiaomi_sm8350/actions/runs/50479941039/artifacts/17307365043).
Its SHA-256 is `19f30253d3a4886ba7b07a13a635798deec236f59e5786a2278745ba8306a906`;
that ZIP still includes the custom DTB and passed package validation, but CI did
not test device boot. The user reported five logo-to-reboot cycles without
pstore/log on a 5.4.302 package; the exact ZIP hash used is unconfirmed. The
current kernel-only source change requires a fresh build before use.

Do not confuse it with older packages. The local-only
`artifacts/AnyKernel3-surya-5.4.302-lineage-22.2.zip` has SHA-256
`ffe5b210dfcad27e6cb4d898d62d9cf7575c3c424f751f0be701a20a1c6f75b5` and
contains `Image.gz` but no DTB. The tracked `test-artifacts/AnyKernel3-surya.zip`
has SHA-256 `eae25809c39a38597b1c799abf71b9f3a4eb41893b6a21ba309e63ae4dccbca7`
and contains both `Image.gz` and `dtb`, but its installer predates the current
embedded-DTB extraction check. The exact ZIP used in the reported loops is
still unknown, so neither older package can be tied to that test. No successful
on-device boot has been verified.

The package follows the official LineageOS 22.2 device-tree `BoardConfig.mk` at
commit `e5a8a8a42c95d8ad588f261bdc9d60c75ca3b3fd`: `Image.gz`, DTB included in
boot, header v2, base `0x00000000`, and pagesize 4096. This describes the boot
format only; it does not establish that the custom 5.4 kernel, installed
LineageOS ramdisk, or existing DTBO are compatible.

A boot-config audit found `CONFIG_TMPFS` was missing even though LineageOS 22.2
init mounts tmpfs at `/tmp`, `/mnt/vm`, and `/data_mirror`. `surya_defconfig` now
enables `CONFIG_TMPFS=y` and `CONFIG_TMPFS_POSIX_ACL=y`, matching the official
Surya 4.14 defconfig's ACL setting. The rebuilt config also keeps initrd,
dm-verity, ext4/F2FS, UFS, Binder IPC, and SELinux built in. This removes a
known early-userspace gap; it is not a substitute for an actual boot test.

The earlier aggregate `Image.gz dtbs modules` build passed MODPOST and produced
189 unsigned `.ko` files in the kernel output. Those module outputs predate the
latest SDE patch and the source change disabling forced module-signature
enforcement. A later Actions run compiled a fresh `Image.gz` and DTBs with those
changes and assembled a ZIP, but did not rebuild modules or test the package on
a device. An isolated `modules_install` audit signed temporary copies of all
189 using the build-generated certificate
(SHA-256 fingerprint
`21:4E:B4:7D:08:FE:46:CE:7B:60:09:29:CB:70:DE:BD:6F:41:81:2D:CD:C4:DA:B7:55:CD:F5:E1:69:EF:EB:3E`).
The earlier all-unsigned result was an audit false negative: the check expected
a NUL after the signature marker, while `sign-file` appends a newline. The
corrected check confirmed signatures on all 189 staged modules. The missing
exports were addressed by enabling the Xiaomi hardware-ID module
for the camera DLKM, connecting the SM6150 QDSP6v2 techpack to ALSA
compressed-offload support, and disabling the non-target 60 GHz
WIL6210/MSM_11AD drivers while keeping `DEBUG_FS` disabled.

The AnyKernel ZIP intentionally includes none of those modules. No depmod
index was generated in the isolated signing audit; the complete module set,
load order, device-trusted signer, and compatibility with the installed vendor
image have not been established. `surya_defconfig` now leaves
`CONFIG_MODULE_SIG_FORCE` unset while keeping signature verification enabled;
this avoids rejecting a vendor module solely because its signer is unknown.
Permissive module loading taints the kernel and does not guarantee symbol or
ABI compatibility.

The inspected vendor `netmgrd.rc` requests `rmnet_ctl` and `rmnet_core` at boot,
and can request `rmnet_shs`, `rmnet_perf`, and `rmnet_offload`. This kernel build
produced `rmnet_ctl`, `rmnet_core`, `rmnet_shs`, and `rmnet_offload`, but no
`rmnet_perf.ko`; the inspected vendor source has no prebuilt `.ko` or module
load-list files, and the device tree declares no vendor kernel modules. The
manual netmgrd rules use `modprobe`; `rmnet_shs` and `rmnet_offload` depend on
`rmnet_core`, so loading depends on the device-side `modules.dep` and modules
being present. KernelSU support was not found in this kernel source; replacing
the kernel would not be expected to preserve KernelSU root.

The user reports five logo-to-reboot cycles on a 5.4.302 device test with no
pstore/log. The exact ZIP hash used is not known, and no successful boot has
been confirmed. Treat the archive as an assembled build artifact, not a
validated daily-use package. The older 4.14.356 diagnostic ZIP in
`test-artifacts/` remains withdrawn and must not be reused.

Persistent function tracing is compiled in but remains off until requested,
since recording every function call is highly intrusive. With root and debugfs
mounted, enable it with:

```sh
echo 1 > /sys/kernel/debug/pstore/record_ftrace
```

Write `0` to the same file to stop it. This trace is intended for targeted
troubleshooting, not routine use.
