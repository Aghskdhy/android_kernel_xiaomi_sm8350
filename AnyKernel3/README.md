# AnyKernel3 for Xiaomi Surya/Karna

This directory contains a device-specific AnyKernel3 installer for the Surya/Karna
family. The AnyKernel3 framework and binary tools are vendored from
[`osm0sis/AnyKernel3`](https://github.com/osm0sis/AnyKernel3), pinned at commit
`41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`. The upstream `LICENSE` is retained.

## What the installer writes

- Replaces the kernel in the existing, non-slot `boot` partition at
  `/dev/block/bootdevice/by-name/boot`.
- Uses the built `Image.gz` and `sdmmagpie-surya.dtb` as the kernel and boot DTB.
- Dumps and repacks the installed boot image so its current ramdisk and
  compression format are retained.
- Does not flash `dtbo`, recovery, vendor, or userdata, and does not install
  kernel modules.

The device check accepts `surya` and `karna`, matching the device tree's OTA
assert list. Do not bypass the check on another device. Creating this zip only
packages the kernel; it does not validate the target's ICE, KeyMint, or fscrypt
compatibility.

## Build the flashable zip

Build the kernel with the Surya configuration and the toolchain/options intended
for the device. The build output must contain these files:

```text
arch/arm64/boot/Image.gz
arch/arm64/boot/dts/vendor/qcom/sdmmagpie-surya.dtb
```

Then run:

```sh
scripts/build-anykernel3.sh /path/to/kernel-out
```

The default output is `out/AnyKernel3-surya.zip`. An alternate output path can
be supplied as the second argument:

```sh
scripts/build-anykernel3.sh /path/to/kernel-out /path/to/output.zip
```

The build script assembles a temporary package and does not copy generated
images into this source directory. The README is for developers and is not
included in the flashable zip.

## Kernel logging and diagnostics

The Surya config keeps timestamped/caller-tagged printk output, a 256 KiB base
kernel log buffer plus the configured per-CPU contribution, dynamic debug,
function tracing, and pstore/ramoops. Dynamic-debug callsites are compiled in
but **are not enabled globally at boot**. The default console/message log
levels are retained; this avoids turning every `pr_debug()` and `dev_dbg()` into
boot-time output. Android `logcat` is userspace logging and is separate from
these kernel logs.

The 4 MiB ramoops reservation retains panic/oops records and the other buffers:
2 MiB for four 512 KiB dmesg records, 512 KiB for kernel console output, 1 MiB
for pmsg, and 512 KiB for persistent ftrace. After a reboot, pstore records
are normally available under `/sys/fs/pstore` if Android userspace mounts or
exports pstore. The revised config has compiled locally into `Image.gz` and
the Surya DTB with LineageOS Clang r416183b 12.0.5, but it is **not**
boot-tested. No new ZIP was created because compatibility of the 5.4 kernel
with the installed LineageOS 22.2 boot/modules has not been validated. The
older ZIP in `test-artifacts/` is not validated and must not be reused.

Persistent function tracing is compiled in but remains off until requested,
since recording every function call is highly intrusive. With root and debugfs
mounted, enable it with:

```sh
echo 1 > /sys/kernel/debug/pstore/record_ftrace
```

Write `0` to the same file to stop it. This trace is intended for targeted
troubleshooting, not routine use.
