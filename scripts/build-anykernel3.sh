#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Build a Surya/Karna AnyKernel3 package using the LineageOS 22.2 boot layout.
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
ak_dir="$repo_root/AnyKernel3"

kernel_out=${1:-${KERNEL_OUT:-}}
output_zip=${2:-${OUTPUT_ZIP:-"$repo_root/artifacts/AnyKernel3-surya-5.4.302-lineage-22.2-dtb-candidate.zip"}}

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
kernel_config="$kernel_out/.config"
kernel_release_file="$kernel_out/include/config/kernel.release"
for input in "$kernel_image" "$surya_dtb" "$kernel_config" "$kernel_release_file"; do
	if [[ ! -s "$input" ]]; then
		echo "Required non-empty build output is missing: $input" >&2
		exit 2
	fi
done

for cmd in awk git gzip sha256sum python3 unzip zip zipinfo; do
	command -v "$cmd" >/dev/null 2>&1 || {
		echo "Missing host package-validation tool: $cmd" >&2
		exit 2
	}
done
if [[ ! -d "$ak_dir" || ! -s "$ak_dir/anykernel.sh" || ! -s "$ak_dir/tools/ak3-core.sh" ]]; then
	echo "AnyKernel3 installer template is incomplete: $ak_dir" >&2
	exit 2
fi

kernel_release=$(<"$kernel_release_file")
case "$kernel_release" in
	5.4.302*) ;;
	*)
		echo "Refusing unexpected kernel release: $kernel_release (expected 5.4.302*)" >&2
		exit 2
		;;
esac
boot_config=(
	CONFIG_ARCH_SDMMAGPIE=y
	CONFIG_BLK_DEV_INITRD=y
	CONFIG_TMPFS=y
	CONFIG_TMPFS_POSIX_ACL=y
	CONFIG_BLK_DEV_DM=y
	CONFIG_DM_CRYPT=y
	CONFIG_DM_DEFAULT_KEY=y
	CONFIG_DM_VERITY=y
	CONFIG_EXT4_FS=y
	CONFIG_F2FS_FS=y
	CONFIG_FS_ENCRYPTION=y
	CONFIG_SCSI_UFSHCD=y
	CONFIG_SCSI_UFSHCD_PLATFORM=y
	CONFIG_SCSI_UFS_QCOM=y
	CONFIG_ANDROID_BINDER_IPC=y
	CONFIG_SECURITY_SELINUX=y
	CONFIG_MODULE_SIG=y
	CONFIG_MODULE_SIG_ALL=y
	CONFIG_PSTORE=y
	CONFIG_PSTORE_RAM=y
	CONFIG_PSTORE_CONSOLE=y
)
for setting in "${boot_config[@]}"; do
	grep -Fqx "$setting" "$kernel_config" || {
		echo "Build config is missing boot-critical Surya setting: $setting" >&2
		exit 2
	}
done
if ! grep -Fqx '# CONFIG_MODULE_SIG_FORCE is not set' "$kernel_config"; then
	echo "Forced module signatures are unsafe for the unaudited vendor module set." >&2
	exit 2
fi
if grep -Eq '^CONFIG_(DEBUG_FS|PAGE_OWNER)=y$' "$kernel_config"; then
	echo "The official device-tree vendor/debugfs.config fragment was not applied." >&2
	exit 2
fi

gzip -t "$kernel_image"
python3 - "$surya_dtb" <<'PY'
from pathlib import Path
import struct
import sys

path = Path(sys.argv[1])
data = path.read_bytes()
if len(data) < 40 or data[:4] != b"\xd0\x0d\xfe\xed":
    raise SystemExit(f"Invalid flattened device tree: {path}")
(
    _, total_size, struct_offset, strings_offset, reserve_offset, version,
    _, _, strings_size, struct_size,
) = struct.unpack_from(">10I", data)
if total_size < 40 or total_size > len(data):
    raise SystemExit(f"Invalid DTB total size in header: {total_size}")
if version < 17:
    raise SystemExit(f"Unsupported DTB header version {version}; expected version 17 or newer")
if not (40 <= struct_offset <= total_size and struct_offset + struct_size <= total_size):
    raise SystemExit("Invalid DTB structure-block bounds")
if not (40 <= strings_offset <= total_size and strings_offset + strings_size <= total_size):
    raise SystemExit("Invalid DTB strings-block bounds")
if not (40 <= reserve_offset < total_size):
    raise SystemExit("Invalid DTB memory-reservation-map offset")

structure = data[struct_offset:struct_offset + struct_size]
strings = data[strings_offset:strings_offset + strings_size]
FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9

def fdt_string(offset, table, label):
    if offset < 0 or offset >= len(table):
        raise SystemExit(f"Invalid DTB {label} string offset: {offset}")
    end = table.find(b"\0", offset)
    if end < 0:
        raise SystemExit(f"Unterminated DTB {label} string")
    try:
        return table[offset:end].decode("ascii")
    except UnicodeDecodeError as exc:
        raise SystemExit(f"Non-ASCII DTB {label}: {exc}")

root = {}
ramoops = {}
stack = []
pos = 0
saw_end = False
while pos + 4 <= len(structure):
    token = struct.unpack_from(">I", structure, pos)[0]
    pos += 4
    if token == FDT_BEGIN_NODE:
        end = structure.find(b"\0", pos)
        if end < 0:
            raise SystemExit("Unterminated node name in DTB structure")
        node = fdt_string(pos, structure, "node name")
        pos = (end + 4) & ~3
        stack.append(node)
    elif token == FDT_END_NODE:
        if not stack:
            raise SystemExit("Unbalanced node end in DTB structure")
        stack.pop()
    elif token == FDT_PROP:
        if not stack or pos + 8 > len(structure):
            raise SystemExit("Invalid property token in DTB structure")
        length, name_offset = struct.unpack_from(">II", structure, pos)
        pos += 8
        end = pos + length
        if end > len(structure):
            raise SystemExit("DTB property extends beyond structure block")
        name = fdt_string(name_offset, strings, "property name")
        value = structure[pos:end]
        pos = (end + 3) & ~3
        if stack == [""]:
            root[name] = value
        elif stack == ["", "reserved-memory", "ramoops@9d800000"]:
            ramoops[name] = value
    elif token == FDT_NOP:
        continue
    elif token == FDT_END:
        saw_end = True
        break
    else:
        raise SystemExit(f"Unknown DTB structure token: {token}")
if not saw_end:
    raise SystemExit("DTB structure has no FDT_END token")

def string_list(properties, name):
    value = properties.get(name)
    if value is None or not value.endswith(b"\0"):
        raise SystemExit(f"DTB is missing terminated string property {name}")
    try:
        return [part.decode("ascii") for part in value[:-1].split(b"\0")]
    except UnicodeDecodeError as exc:
        raise SystemExit(f"Non-ASCII DTB string in {name}: {exc}")

def property_cells(properties, name):
    value = properties.get(name)
    if value is None or len(value) == 0 or len(value) % 4:
        raise SystemExit(f"DTB is missing a valid cell property {name}")
    return list(struct.unpack(f">{len(value) // 4}I", value))

if string_list(root, "model") != ["Xiaomi Redmi Note 10 Pro (Surya)"]:
    raise SystemExit(f"DTB root has an unexpected model: {string_list(root, 'model')!r}")
root_compatible = set(string_list(root, "compatible"))
if not {"xiaomi,surya", "qcom,sdmmagpie"}.issubset(root_compatible):
    raise SystemExit(f"DTB root compatible does not identify Surya/SDM Magpie: {sorted(root_compatible)!r}")
for name, expected in (("qcom,msm-id", [0x16d, 0]), ("qcom,board-id", [0, 0])):
    actual = property_cells(root, name)
    if actual != expected:
        raise SystemExit(f"Unexpected Surya DTB {name}: {actual!r}, expected {expected!r}")

if not ramoops:
    raise SystemExit("DTB is missing /reserved-memory/ramoops@9d800000")
if string_list(ramoops, "compatible") != ["ramoops"]:
    raise SystemExit("Surya ramoops node has an unexpected compatible property")
expected_cells = {
    "reg": [0, 0x9d800000, 0, 0x400000],
    "record-size": [0x80000],
    "console-size": [0x80000],
    "pmsg-size": [0x100000],
    "ftrace-size": [0x80000],
}
for name, expected in expected_cells.items():
    actual = property_cells(ramoops, name)
    if actual != expected:
        raise SystemExit(f"Unexpected Surya ramoops {name}: {actual!r}, expected {expected!r}")
PY
surya_dtb_sha=$(sha256sum "$surya_dtb" | awk '{print $1}')

if [[ "$output_zip" != /* ]]; then
	output_zip="$repo_root/$output_zip"
fi
case "$output_zip" in
	*.zip) ;;
	*) echo "Output filename must end in .zip: $output_zip" >&2; exit 2 ;;
esac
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
# The kernel port is built with this Surya-specific DTB. Keep the separate
# DTBO partition untouched, and have the installer refuse un-audited DTBOs.

python3 - "$work_dir/anykernel.sh" "$kernel_release" "$surya_dtb_sha" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
text, label_count = re.subn(
    r"^kernel\.string=.*$",
    f"kernel.string=Surya/Karna {sys.argv[2]} kernel + DTB candidate (LineageOS 22.2)",
    text,
    count=1,
    flags=re.MULTILINE,
)
text, dtb_count = re.subn(
    r"^EXPECTED_DTB_SHA256=.*$",
    f"EXPECTED_DTB_SHA256={sys.argv[3]}",
    text,
    count=1,
    flags=re.MULTILINE,
)
if label_count != 1 or dtb_count != 1:
    raise SystemExit("Could not set the package label and DTB checksum in anykernel.sh")
path.write_text(text)
PY

kernel_image_sha=$(sha256sum "$kernel_image" | awk '{print $1}')
kernel_base=$(git -C "$repo_root" rev-parse HEAD)
build_compiler=${BUILD_COMPILER:-"not recorded by this packaging-only script; consult the build log"}
build_toolchain=${BUILD_TOOLCHAIN:-"not recorded by this packaging-only script; consult the build log"}
build_configuration=${BUILD_CONFIGURATION:-"surya_defconfig + vendor/debugfs.config (validated settings)"}
if [[ -n "$(git -C "$repo_root" status --porcelain --untracked-files=all)" ]]; then
	kernel_tree_status="dirty worktree at packaging time; correlate payload hashes with the build log"
else
	kernel_tree_status="clean at packaging time"
fi
device_tree_revision=e5a8a8a42c95d8ad588f261bdc9d60c75ca3b3fd
cat >"$work_dir/package-info.txt" <<EOF
Xiaomi Surya/Karna 5.4.302+ AnyKernel3 package

Build result: kernel payload assembled as an AnyKernel3 boot-image installer.
Kernel release: $kernel_release
Kernel source repository: Aghskdhy/android_kernel_xiaomi_sm8350
Kernel source base commit: $kernel_base
Kernel source tree status at packaging time: $kernel_tree_status
Packaging only: this script reuses supplied output artifacts and does not run make.
Image freshness and whether every local source edit was included must be checked
against the build log; this packaging step does not infer either from timestamps.
Compiler: $build_compiler
Cross-toolchain: $build_toolchain
Kernel config: $build_configuration
Boot-critical settings checked: initrd, tmpfs+POSIX ACL, dm-verity, ext4/F2FS,
UFS host/controller, binder IPC, SELinux, and pstore/ramoops console support are built in.
Forced module-signature enforcement is disabled so unknown vendor keys do not
block existing modules; module ABI compatibility remains unverified.

LineageOS/android_device_xiaomi_surya, branch lineage-22.2:
  commit: $device_tree_revision
  BOARD_KERNEL_IMAGE_NAME: Image.gz
  BOARD_INCLUDE_DTB_IN_BOOTIMG: true
  BOARD_MKBOOTIMG_ARGS: --header_version 2
  BOARD_KERNEL_BASE: 0x00000000
  BOARD_KERNEL_PAGESIZE: 4096
  BOARD_KERNEL_SEPARATED_DTBO: true
  BOARD_BOOTIMAGE_PARTITION_SIZE: 134217728
  BOARD_DTBOIMG_PARTITION_SIZE: 25165824

Installer target: /dev/block/bootdevice/by-name/boot (non-slot); device check: surya/karna.
The installer checks the packaged DTB SHA-256 ($surya_dtb_sha), unpacks the
existing header-v2 boot image, and aborts unless an embedded DTB section was
extracted. It then repacks Image.gz and the newly built Surya DTB while
preserving the installed ramdisk and boot-header fields. It does not flash
DTBO or install kernel modules. Before writing the boot image, the installer
requires the separate DTBO partition to match the audited official LineageOS
22.2 2026-12-14 image exactly:
  SHA-256: a1f93d2abd0ded5fafb73a3109c3544caf604751cffda63336c3213fffc3cfb4
The stock DTBO table has one ID 0 / revision 0 entry compatible with
qcom,sdmmagpie; the packaged Surya DTB carries qcom,board-id <0 0> and
qcom,msm-id <365 0>. This is a metadata-level match only; the overlay has not
been applied to this DTB in a runtime test. If the device DTBO hash differs,
the installer aborts rather than mixing an un-audited pair.

Prior module build audit (not run by this packaging script): the aggregate
Image.gz/dtbs/modules build passed MODPOST and produced 189 unsigned .ko files.
A separate isolated
modules_install audit signed staged copies of all 189 with the build-generated
certificate (SHA-256 fingerprint
21:4E:B4:7D:08:FE:46:CE:7B:60:09:29:CB:70:DE:BD:6F:41:81:2D:CD:C4:DA:B7:55:CD:F5:E1:69:EF:EB:3E).
The earlier missing symbols were resolved by building MI_HARDWARE_ID, wiring
the SM6150 QDSP6v2 techpack to ALSA compressed-offload support, and disabling
the non-target 60 GHz WIL6210/MSM_11AD drivers while keeping DEBUG_FS disabled.
This ZIP intentionally ships no modules: no depmod dependency index was built,
and the complete module set/load order and compatibility with the installed
vendor image have not been audited. The device's trusted signer is unknown.

Vendor netmgrd.rc requests rmnet_ctl and rmnet_core at boot and can request
rmnet_shs, rmnet_perf, and rmnet_offload. The build produced rmnet_ctl,
rmnet_core, rmnet_shs, and rmnet_offload, but no rmnet_perf. The inspected
vendor source contains no prebuilt .ko files or module load-list files, and the
device tree declares no vendor kernel modules. The manual netmgrd rules use
modprobe; rmnet_shs and rmnet_offload depend on rmnet_core, so their load
sequence still depends on device-side modules.dep and module availability.
Compatibility with the modules already on a device is unverified. KernelSU
support was not found in this kernel source.

SHA-256 Image.gz: $kernel_image_sha
SHA-256 packaged Surya DTB: $surya_dtb_sha

Status: package validation only; no successful device boot has been verified.
The user reports a reboot loop on a 5.4.302 test, but the exact ZIP hash is not
confirmed. Compatibility with the current ramdisk, vendor modules, and separate
DTBO has not been established. Do not treat this as validated for daily use.
EOF

find "$work_dir" -type f -name '*placeholder' -delete
find "$work_dir" -depth -type d -empty -delete
(
	cd "$work_dir"
	zip -q -r9 "$tmp_zip" . -x README.md '*placeholder'
)
unzip -tq "$tmp_zip"
entries=$(zipinfo -1 "$tmp_zip")
for required in Image.gz dtb anykernel.sh tools/ak3-core.sh tools/magiskboot package-info.txt; do
	grep -Fqx "$required" <<<"$entries" || {
		echo "Package is missing required entry: $required" >&2
		exit 2
	}
done
if grep -Eq '(^|/)(boot\.img|dtbo(\.img)?|ramdisk(\.cpio.*)?|modules/.*\.ko)$|(^|/)[^/]+\.(dtbo|ko|dtb)$' <<<"$entries"; then
	echo "Unexpected full boot image, DTBO, ramdisk, alternate DTB, or module payload in package." >&2
	exit 2
fi
packaged_dtb_sha=$(unzip -p "$tmp_zip" dtb | sha256sum | awk '{print $1}')
if [[ "$packaged_dtb_sha" != "$surya_dtb_sha" ]]; then
	echo "Packaged DTB hash does not match the validated Surya DTB." >&2
	exit 2
fi
mv -f -- "$tmp_zip" "$output_zip"
(
	cd "$output_dir"
	sha256sum "$(basename -- "$output_zip")" >"$(basename -- "$output_zip").sha256"
)
printf 'Created %s\n' "$output_zip"
printf 'Kernel release: %s\n' "$kernel_release"
printf 'SHA-256: %s\n' "$(awk '{print $1}' "$output_zip.sha256")"
