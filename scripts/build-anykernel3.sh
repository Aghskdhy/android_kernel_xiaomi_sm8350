#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Package a Surya/Karna kernel build as a flashable AnyKernel3 zip.
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
ak_dir="$repo_root/AnyKernel3"

kernel_out=${1:-${KERNEL_OUT:-}}
output_zip=${2:-${OUTPUT_ZIP:-"$repo_root/out/AnyKernel3-surya.zip"}}

if [[ -z "$kernel_out" ]]; then
	echo "Usage: $0 <kernel-out-dir> [output.zip]" >&2
	echo "       or set KERNEL_OUT and optionally OUTPUT_ZIP" >&2
	exit 2
fi
if [[ ! -d "$kernel_out" ]]; then
	echo "Kernel output directory not found: $kernel_out" >&2
	exit 2
fi
kernel_out=$(cd -- "$kernel_out" && pwd)

kernel_image="$kernel_out/arch/arm64/boot/Image.gz"
surya_dtb="$kernel_out/arch/arm64/boot/dts/vendor/qcom/sdmmagpie-surya.dtb"
for input in "$kernel_image" "$surya_dtb"; do
	if [[ ! -s "$input" ]]; then
		echo "Required non-empty build output is missing: $input" >&2
		exit 2
	fi
done

if ! command -v zip >/dev/null 2>&1; then
	echo "The host 'zip' utility is required to create the AnyKernel3 package." >&2
	exit 2
fi

if [[ "$output_zip" != /* ]]; then
	output_zip="$repo_root/$output_zip"
fi
output_dir=$(dirname -- "$output_zip")
mkdir -p -- "$output_dir"

work_dir=$(mktemp -d "${TMPDIR:-/tmp}/anykernel3-surya.XXXXXX")
tmp_zip="$output_zip.tmp.$$"
cleanup() {
	rm -rf -- "$work_dir"
	rm -f -- "$tmp_zip"
}
trap cleanup EXIT

cp -a -- "$ak_dir/." "$work_dir/"
cp -- "$kernel_image" "$work_dir/Image.gz"
cp -- "$surya_dtb" "$work_dir/dtb"

(
	cd -- "$work_dir"
	zip -q -r9 "$tmp_zip" . -x README.md '*placeholder'
)
mv -f -- "$tmp_zip" "$output_zip"
printf 'Created %s\n' "$output_zip"
