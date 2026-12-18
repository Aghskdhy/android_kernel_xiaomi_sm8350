#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Build a diagnostic Surya kernel from the official LineageOS 22.2 kernel source.
# The AnyKernel package intentionally omits DTB/ramdisk so the device's current
# boot-image DTB and ramdisk are preserved during installation.
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)

build_root=${BUILD_ROOT:-"${TMPDIR:-/tmp}/surya-lineage22.2"}
mkdir -p "$build_root"

kernel_repo=https://github.com/LineageOS/android_kernel_xiaomi_surya.git
kernel_branch=lineage-22.2
kernel_commit=21aca2e848f6697311ad801176e4c4aa4ddc52c7
clang_repo=https://github.com/LineageOS/android_prebuilts_clang_kernel_linux-x86_clang-r416183b.git
clang_branch=lineage-20.0
clang_commit=54220fd601050b350b2af7adc913089ebf0e7aed
gcc_repo=https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9.git
gcc_branch=lineage-19.1
gcc_commit=5e030eafe024784a73cdf47e6936ac0dbfc763dc

clone_pinned() {
	local url=$1 branch=$2 expected=$3 destination=$4
	if [[ ! -d "$destination/.git" ]]; then
		mkdir -p "$(dirname -- "$destination")"
		git clone --depth=1 --single-branch --branch "$branch" "$url" "$destination"
	fi
	local actual
	actual=$(git -C "$destination" rev-parse HEAD)
	if [[ "$actual" != "$expected" ]]; then
		echo "Unexpected source revision in $destination" >&2
		echo "  expected: $expected" >&2
		echo "  actual:   $actual" >&2
		echo "Update the pins deliberately before building from a newer branch head." >&2
		exit 2
	fi
}

kernel_src=${KERNEL_SRC:-"$build_root/android_kernel_xiaomi_surya"}
clang_root=${CLANG_ROOT:-"$build_root/clang-r416183b"}
gcc_root=${GCC_ROOT:-"$build_root/gcc-4.9"}
clone_pinned "$kernel_repo" "$kernel_branch" "$kernel_commit" "$kernel_src"
clone_pinned "$clang_repo" "$clang_branch" "$clang_commit" "$clang_root"
clone_pinned "$gcc_repo" "$gcc_branch" "$gcc_commit" "$gcc_root"

for cmd in git make perl python3 openssl pkg-config zip unzip zipinfo gzip sha256sum nproc; do
	command -v "$cmd" >/dev/null 2>&1 || {
		echo "Missing host build dependency: $cmd" >&2
		exit 2
	}
done
if ! command -v pkg-config >/dev/null 2>&1 || ! pkg-config --exists libcrypto; then
	echo "pkg-config and the OpenSSL development files are required (libssl-dev on Ubuntu)." >&2
	exit 2
fi

host_bin="$build_root/host-bin"
mkdir -p "$host_bin"
if ! command -v bc >/dev/null 2>&1; then
	if command -v busybox >/dev/null 2>&1; then
		ln -sf "$(command -v busybox)" "$host_bin/bc"
		export PATH="$host_bin:$PATH"
	else
		echo "Missing host build dependency: bc (or busybox with the bc applet)" >&2
		exit 2
	fi
fi

export PATH="$clang_root/bin:$gcc_root/bin:$PATH"
export ARCH=arm64
export HOSTCC="$clang_root/bin/clang"
export HOSTCXX="$clang_root/bin/clang++"

cross_compile="$gcc_root/bin/aarch64-linux-androidkernel-"
config_args=(ARCH=arm64 "HOSTCC=$HOSTCC" "HOSTCXX=$HOSTCXX")
make_args=(
	ARCH=arm64
	"CROSS_COMPILE=$cross_compile"
	"CC=$clang_root/bin/clang"
	"LD=$clang_root/bin/ld.lld"
	"AR=$clang_root/bin/llvm-ar"
	"NM=$clang_root/bin/llvm-nm"
	"OBJCOPY=$clang_root/bin/llvm-objcopy"
	"OBJDUMP=$clang_root/bin/llvm-objdump"
	"STRIP=$clang_root/bin/llvm-strip"
	CLANG_TRIPLE=aarch64-linux-gnu-
	"HOSTCC=$HOSTCC"
	"HOSTCXX=$HOSTCXX"
)

kernel_out=${KERNEL_OUT:-"$build_root/out"}
mkdir -p "$kernel_out"
make -C "$kernel_src" O="$kernel_out" "${config_args[@]}" surya_defconfig
"$kernel_src/scripts/kconfig/merge_config.sh" -m -O "$kernel_out" \
	"$kernel_out/.config" \
	"$kernel_src/arch/arm64/configs/vendor/debugfs.config" \
	"$repo_root/configs/surya-lineage-22.2-debug.config"
make -C "$kernel_src" O="$kernel_out" "${config_args[@]}" olddefconfig

required_config=(
	'CONFIG_CMDLINE="cgroup_disable=pressure dyndbg=+p"'
	CONFIG_CMDLINE_EXTEND=y
	CONFIG_DEBUG_FS=y
	CONFIG_DYNAMIC_DEBUG=y
	CONFIG_FTRACE=y
	CONFIG_FUNCTION_TRACER=y
	CONFIG_FUNCTION_GRAPH_TRACER=y
	CONFIG_PSTORE=y
	CONFIG_PSTORE_CONSOLE=y
	CONFIG_PSTORE_PMSG=y
	CONFIG_PSTORE_RAM=y
	CONFIG_PSTORE_ZLIB_COMPRESS=y
	CONFIG_LOG_BUF_SHIFT=18
)
for setting in "${required_config[@]}"; do
	grep -Fqx "$setting" "$kernel_out/.config" || {
		echo "Expected diagnostic config is missing after olddefconfig: $setting" >&2
		exit 2
	}
done
if grep -Fqx 'CONFIG_MODULE_SIG_FORCE=y' "$kernel_out/.config"; then
	echo "Refusing to build with forced module-signature enforcement." >&2
	exit 2
fi

kernel_release=$(make -s -C "$kernel_src" O="$kernel_out" "${make_args[@]}" kernelrelease)
if [[ "$kernel_release" != 4.14.356-openela-rc1 ]]; then
	echo "Unexpected kernel release: $kernel_release" >&2
	exit 2
fi

# Build only the kernel image. The official Surya boot image carries a device-
# specific DTB/DTBO arrangement; AnyKernel keeps the installed DTB and ramdisk.
make -C "$kernel_src" O="$kernel_out" -j"${JOBS:-$(nproc)}" \
	"${make_args[@]}" Image.gz
image="$kernel_out/arch/arm64/boot/Image.gz"
test -s "$image"
gzip -t "$image"

# The first reported Surya device test of this diagnostic image did not boot.
# Keep the kernel build available for forensic work, but withhold the ZIP by
# default until the failure is understood and a corrected image is validated.
if [[ ${RECREATE_WITHDRAWN_ZIP_FOR_FORENSICS:-0} != 1 ]]; then
	echo "Kernel image built: $image"
	echo "No ZIP created: the previous diagnostic kernel failed to boot on Surya." >&2
	exit 0
fi
echo "WARNING: recreating a withdrawn ZIP for forensic analysis only; do not flash it." >&2

output_zip=${OUTPUT_ZIP:-"$repo_root/test-artifacts/AnyKernel3-surya-lineage-22.2-debug.zip"}
if [[ "$output_zip" != /* ]]; then
	output_zip="$repo_root/$output_zip"
fi
output_dir=$(dirname -- "$output_zip")
mkdir -p "$output_dir"
tmp_zip="$output_zip.tmp.$$"
stage=$(mktemp -d "${TMPDIR:-/tmp}/ak3-surya-lineage22.2.XXXXXX")
cleanup() {
	rm -rf -- "$stage"
	rm -f -- "$tmp_zip"
}
trap cleanup EXIT

cp -a -- "$repo_root/AnyKernel3/." "$stage/"
cp -- "$image" "$stage/Image.gz"
[[ ! -e "$stage/dtb" ]] || {
	echo "AnyKernel template unexpectedly contains a DTB; refusing to replace the phone's DTB." >&2
	exit 2
}
python3 - "$stage/anykernel.sh" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
text, count = re.subn(
    r"^kernel\.string=.*$",
    "kernel.string=LineageOS 22.2 Surya 4.14.356 diagnostic kernel",
    text,
    count=1,
    flags=re.MULTILINE,
)
if count != 1:
    raise SystemExit("Could not set the diagnostic package label")
path.write_text(text)
PY
cat > "$stage/version" <<EOF
Diagnostic kernel for Xiaomi Surya / official LineageOS 22.2
Kernel: $kernel_release
Kernel source: LineageOS/android_kernel_xiaomi_surya @ $kernel_commit
Compiler: LineageOS clang-r416183b @ $clang_commit
The installed boot-image DTB and ramdisk are preserved by the installer.
This image has compiled successfully but has not been device boot-tested.
EOF
(
	cd "$stage"
	zip -q -r9 "$tmp_zip" . -x README.md '*placeholder'
)
unzip -tq "$tmp_zip"
zipinfo -1 "$tmp_zip" | grep -Fxq Image.gz
if zipinfo -1 "$tmp_zip" | grep -Eq '^(dtb|dtb\.img|Image\.gz-dtb)$'; then
	echo "Unexpected DTB payload found in package." >&2
	exit 2
fi
mv -f -- "$tmp_zip" "$output_zip"
sha256sum "$output_zip" | tee "$output_zip.sha256"
printf 'Created %s\n' "$output_zip"
printf 'Kernel release: %s\n' "$kernel_release"
