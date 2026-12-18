# Surya LineageOS 22.2 diagnostic kernel — WITHDRAWN

> Historical note only: the active target is the in-tree Surya 5.4.302 kernel. This document records a mistaken 4.14.356 build attempt and its withdrawal.
>
> **Do not flash this diagnostic build.** A device test was reported not to boot on Surya; the device has since been restored. The cause is not known, and no replacement has been validated. The successful compile, gzip check, and ZIP integrity check did **not** establish boot compatibility.

This is the postmortem and reproducible build record for the official LineageOS 22.2 Surya kernel (`LineageOS/android_kernel_xiaomi_surya`, branch `lineage-22.2`), separate from this repository's local 5.4 kernel. The failed ZIP was removed from the current branch; its original contents remain in Git history at commit `6995dfa62` for forensic comparison only.

## What was verified

- Source commit: `21aca2e848f6697311ad801176e4c4aa4ddc52c7`.
- Kernel release: `4.14.356-openela-rc1`.
- Clang: LineageOS `clang-r416183b`, commit `54220fd601050b350b2af7adc913089ebf0e7aed`.
- `Image.gz` compiled and passed `gzip -t`; the ZIP passed its archive-integrity check.
- The package's installer text selected `/dev/block/bootdevice/by-name/boot`, with `IS_SLOT_DEVICE=0`, and the archive contained no replacement DTB/DTBO or ramdisk payload.

These are build and static-package checks only. The AnyKernel framework's repacking behavior on the user's actual boot image, kernel/ROM build compatibility, and successful device boot were not verified. The installed boot image, exact ROM build ID, installation log, and failure/panic logs are unavailable, so the root cause cannot be responsibly assigned.

## Risk to review before any future build

The withdrawn config enabled global dynamic debug (`dyndbg=+p`) and raised console/message log levels. That is unusually verbose and could contribute to excessive boot-time logging, but there is no evidence proving it caused this failure. The package also replaced the kernel while retaining the device's existing boot-image components; that repacking path was not exercised on the device. Do not produce another flashable package by merely repeating the old build.

## Build / package status

The build script still supports reproducing the kernel image for forensic analysis. By default it stops after building and checking `Image.gz`, before creating a ZIP, because the previous device test failed. An explicit `RECREATE_WITHDRAWN_ZIP_FOR_FORENSICS=1` override exists only to reproduce the old archive for forensic comparison; it does not make that archive safe to flash. To resume normal packaging, first identify and address the failure, then make a corrected image and validate it on-device with a known-good recovery path.

The earlier ZIP was an ordinary branch artifact, not a GitHub Release asset. It has been withdrawn from the branch and must not be reused.

## Safe evidence collection from the restored device

Do not flash another kernel to gather evidence. If the device is currently booted and ADB is available, try these read-only commands before rebooting again:

```sh
adb shell ls -la /sys/fs/pstore
adb pull /sys/fs/pstore ./surya-pstore
adb bugreport surya-bugreport.zip
```

If access to `/sys/fs/pstore` is denied, do not change permissions or install anything; report that result. Useful details for diagnosis are the exact LineageOS build filename/build date, what the failed boot looked like (black screen, stuck logo, repeated reboot, or fastboot), and how the device was restored. Do not share personal data from a bugreport; review/redact it first.
