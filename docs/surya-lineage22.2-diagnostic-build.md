# Surya LineageOS 22.2 diagnostic kernel build

This is a reproducible build/package recipe for the official LineageOS 22.2 Surya kernel (`LineageOS/android_kernel_xiaomi_surya`, branch `lineage-22.2`). It is separate from this repository's local 5.4 kernel build. The resulting kernel is diagnostic, has **not** been boot-tested on a device, and must not be represented as a confirmed fix for the earlier bootloop.

## Build

Run from this repository root on a Linux x86-64 host with Git, Make, Perl, Python 3, OpenSSL, pkg-config, Info-ZIP (`zip`, `unzip`, `zipinfo`), gzip, `sha256sum`, and `nproc` installed. The script pins the official kernel, LineageOS Clang r416183b, and the Android ARM64 GCC 4.9 support toolchain by commit. It downloads these repositories and keeps the kernel output under `${TMPDIR:-/tmp}/surya-lineage22.2` by default; the generated package goes to `test-artifacts/` in this repository.

```sh
scripts/build-surya-lineage22.2.sh
```

The script merges the official `vendor/debugfs.config` before `configs/surya-lineage-22.2-debug.config`, runs `olddefconfig`, builds `Image.gz` (not the currently failing DTB overlay targets), then assembles and validates the AnyKernel ZIP. To override the locations, set `BUILD_ROOT`, `KERNEL_SRC`, `CLANG_ROOT`, `GCC_ROOT`, `KERNEL_OUT`, `OUTPUT_ZIP`, and/or `JOBS`. On a host that cannot fetch the pinned repositories from GitHub, provide already-populated source/toolchain directories with the corresponding pinned commit IDs.

The published build used host Clang 12.0.5 as `HOSTCC`/`HOSTCXX`; the script requires those binaries in `CLANG_ROOT/bin`. OpenSSL 1.1 development headers and a working `pkg-config --exists libcrypto` are required for host `extract-cert`.

## Package safety and validation

The package includes only the built `Image.gz` and the pinned AnyKernel3 installer framework; it does not include a replacement DTB, DTBO, or ramdisk. `anykernel.sh` targets `/dev/block/bootdevice/by-name/boot`, sets `IS_SLOT_DEVICE=0`, accepts `surya` and `karna`, and retains the installed ramdisk and boot-image compression format. The build script rejects DTB payloads, checks the ZIP structure and compressed kernel, and writes a SHA-256 sidecar.

The expected kernel release is `4.14.356-openela-rc1`. The diagnostic config enables dynamic debug (`dyndbg=+p`), debugfs, ftrace/function tracing, pstore console/pmsg/ram, and a larger log buffer. Review the ZIP and checksum before use. Since device boot validation has not been performed, retain a known-good recovery path and boot image before any device-side testing.

## Output

By default the ZIP is written to `test-artifacts/AnyKernel3-surya-lineage-22.2-debug.zip`, with a `.sha256` sidecar. The output is intentionally an ordinary branch artifact, not a GitHub Release asset.
