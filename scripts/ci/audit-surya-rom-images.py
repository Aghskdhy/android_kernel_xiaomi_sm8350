#!/usr/bin/env python3
"""Produce a read-only structural audit of mirrored Surya boot images.

The script deliberately parses image metadata and selected initramfs directives;
none of the contents are executed. It emits Markdown suitable for a GitHub
check summary.
"""
from __future__ import annotations

import argparse
import bz2
import gzip
import hashlib
import lzma
import re
import struct
import subprocess
from pathlib import Path
from typing import Any


ASSETS = ("boot.img", "dtbo.img", "vbmeta.img")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def align(value: int, page_size: int) -> int:
    if page_size <= 0:
        return value
    return (value + page_size - 1) // page_size * page_size


def safe_text(value: bytes | str, limit: int = 240) -> str:
    if isinstance(value, bytes):
        value = value.decode("utf-8", "replace")
    value = value.replace("\r", " ").replace("\n", " ")
    value = "".join(ch if ch.isprintable() else "?" for ch in value)
    value = value.replace("`", "'").replace("|", "\\|")
    return value[:limit]


def magic_label(data: bytes) -> str:
    if data.startswith(b"\x1f\x8b"):
        return "gzip"
    if data.startswith((b"\x04\x22\x4d\x18", b"\x02\x21\x4c\x18")):
        return "LZ4"
    if data.startswith(b"\xfd7zXZ\x00"):
        return "XZ"
    if data.startswith(b"BZh"):
        return "bzip2"
    if data.startswith(b"\x28\xb5\x2f\xfd"):
        return "Zstandard"
    if data.startswith((b"070701", b"070702")):
        return "uncompressed newc CPIO"
    if data.startswith(b"ANDROID!"):
        return "Android boot image"
    if data.startswith(b"AVB0"):
        return "AVB0"
    if data[:4] in (bytes.fromhex("d7b7ab1e"), bytes.fromhex("1eabb7d7")):
        return "Android DT table"
    return data[:8].hex(" ") or "empty"


def u32(data: bytes, offset: int, endian: str = "<") -> int:
    if offset < 0 or offset + 4 > len(data):
        raise ValueError(f"32-bit field at offset {offset} is out of bounds")
    return struct.unpack_from(endian + "I", data, offset)[0]


def u64(data: bytes, offset: int, endian: str = "<") -> int:
    if offset < 0 or offset + 8 > len(data):
        raise ValueError(f"64-bit field at offset {offset} is out of bounds")
    return struct.unpack_from(endian + "Q", data, offset)[0]


def decode_c_string(data: bytes) -> str:
    return safe_text(data.split(b"\0", 1)[0], 512).strip()


def parse_boot_image(data: bytes) -> tuple[list[str], bytes | None, bytes | None]:
    report: list[str] = []
    embedded_dtb: bytes | None = None
    if not data.startswith(b"ANDROID!"):
        raise ValueError("missing ANDROID! boot image magic")

    version = u32(data, 40)
    if version > 4:
        report.append(f"- Header version `{version}` is newer than this parser supports.")
        return report, None, None

    kernel_size = u32(data, 8)
    if version <= 2:
        ramdisk_size = u32(data, 16)
        second_size = u32(data, 24)
        page_size = u32(data, 36) or 4096
        kernel_offset = page_size
        ramdisk_offset = align(kernel_offset + kernel_size, page_size)
        second_offset = align(ramdisk_offset + ramdisk_size, page_size)
        recovery_dtbo_size = u32(data, 1632) if version >= 1 else 0
        recovery_dtbo_offset = u64(data, 1636) if version >= 1 else 0
        header_size = u32(data, 1644) if version >= 1 else 1632
        dtb_size = u32(data, 1648) if version >= 2 else 0
        dtb_addr = u64(data, 1652) if version >= 2 else 0
        if version >= 2:
            preceding_end = (recovery_dtbo_offset + recovery_dtbo_size
                             if recovery_dtbo_size and recovery_dtbo_offset
                             else second_offset + second_size)
            dtb_offset = align(preceding_end, page_size)
        else:
            dtb_offset = 0
        cmdline = data[64:576] + data[608:1632]
    else:
        # v3/v4 use a fixed 4096-byte page and place the ramdisk after the kernel.
        ramdisk_size = u32(data, 12)
        second_size = 0
        page_size = 4096
        kernel_offset = page_size
        ramdisk_offset = align(kernel_offset + kernel_size, page_size)
        recovery_dtbo_size = 0
        recovery_dtbo_offset = 0
        header_size = u32(data, 20)
        dtb_size = 0
        dtb_addr = 0
        dtb_offset = 0
        cmdline = data[44:44 + 1536]

    report.extend([
        f"- Header version: `{version}`; page size: `{page_size}` bytes; header size: `{header_size}` bytes.",
        f"- Kernel: offset `{kernel_offset}`, size `{kernel_size}` bytes.",
    ])
    if kernel_offset + kernel_size <= len(data):
        kernel = data[kernel_offset:kernel_offset + kernel_size]
        report.append(f"  - SHA-256: `{sha256(kernel)}`; payload magic: `{magic_label(kernel)}`.")
    else:
        report.append("  - **Warning:** kernel section extends beyond `boot.img`.")

    report.append(f"- Ramdisk: offset `{ramdisk_offset}`, size `{ramdisk_size}` bytes.")
    ramdisk: bytes | None = None
    if ramdisk_offset + ramdisk_size <= len(data):
        ramdisk = data[ramdisk_offset:ramdisk_offset + ramdisk_size]
        report.append(f"  - SHA-256: `{sha256(ramdisk)}`; compression/magic: `{magic_label(ramdisk)}`.")
    else:
        report.append("  - **Warning:** ramdisk section extends beyond `boot.img`.")

    report.append(f"- Second-stage section: `{second_size}` bytes.")
    if version >= 1:
        report.append(
            f"- Recovery DTBO: `{recovery_dtbo_size}` bytes at offset `{recovery_dtbo_offset}`."
        )
    if version >= 2:
        report.append(
            f"- Embedded DTB: `{dtb_size}` bytes; DTB load address `0x{dtb_addr:x}`; "
            f"calculated offset `{dtb_offset}`."
        )
        if dtb_size and dtb_offset + dtb_size <= len(data):
            embedded_dtb = data[dtb_offset:dtb_offset + dtb_size]
            model, compatibles = fdt_root_properties(embedded_dtb)
            compat_text = ", ".join(f"`{safe_text(v, 160)}`" for v in compatibles[:8]) or "not decoded"
            model_text = f"; model `{safe_text(model, 160)}`" if model else ""
            report.append(
                f"  - SHA-256: `{sha256(embedded_dtb)}`{model_text}; compatible: {compat_text}."
            )
        elif dtb_size:
            report.append("  - **Warning:** embedded DTB section extends beyond `boot.img`.")
    command_line = decode_c_string(cmdline)
    if command_line:
        report.append(f"- Boot command line: `{safe_text(command_line, 1000)}`.")
    else:
        report.append("- Boot command line: empty in the legacy header fields.")
    return report, ramdisk, embedded_dtb


def decompress_ramdisk(data: bytes) -> tuple[bytes, str]:
    if data.startswith((b"070701", b"070702")):
        return data, "uncompressed newc CPIO"
    if data.startswith(b"\x1f\x8b"):
        return gzip.decompress(data), "gzip"
    if data.startswith(b"\xfd7zXZ\x00"):
        return lzma.decompress(data), "XZ"
    if data.startswith(b"BZh"):
        return bz2.decompress(data), "bzip2"
    if data.startswith((b"\x04\x22\x4d\x18", b"\x02\x21\x4c\x18")):
        result = subprocess.run(
            ["lz4", "-d", "-c"], input=data, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, check=False, timeout=120,
        )
        if result.returncode:
            raise ValueError("LZ4 decode failed: " + safe_text(result.stderr, 300))
        return result.stdout, "LZ4"
    if data.startswith(b"\x28\xb5\x2f\xfd"):
        result = subprocess.run(
            ["zstd", "-d", "-c"], input=data, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, check=False, timeout=120,
        )
        if result.returncode:
            raise ValueError("Zstandard decode failed: " + safe_text(result.stderr, 300))
        return result.stdout, "Zstandard"
    raise ValueError(f"unrecognized ramdisk payload magic `{magic_label(data)}`")


def cpio_entries(data: bytes) -> list[dict[str, Any]]:
    entries: list[dict[str, Any]] = []
    pos = 0
    archives = 0
    magics = (b"070701", b"070702")
    while pos < len(data) and archives < 8 and len(entries) < 25000:
        positions = [data.find(m, pos) for m in magics]
        positions = [p for p in positions if p >= 0]
        if not positions:
            break
        pos = min(positions)
        archives += 1
        while pos + 110 <= len(data):
            magic = data[pos:pos + 6]
            if magic not in magics:
                break
            try:
                fields = [int(data[pos + 6 + i * 8:pos + 14 + i * 8], 16) for i in range(13)]
            except ValueError:
                break
            mode = fields[1]
            file_size = fields[6]
            name_size = fields[11]
            pos += 110
            if name_size <= 0 or pos + name_size > len(data):
                break
            raw_name = data[pos:pos + name_size]
            name = raw_name[:-1] if raw_name.endswith(b"\0") else raw_name
            pos = align(pos + name_size, 4)
            if file_size < 0 or pos + file_size > len(data):
                break
            content = data[pos:pos + file_size]
            pos = align(pos + file_size, 4)
            decoded_name = name.decode("utf-8", "replace")
            if decoded_name == "TRAILER!!!":
                break
            normalized = decoded_name.lstrip("./").strip("/")
            entries.append({"name": normalized, "mode": mode, "data": content})
    return entries


def ramdisk_report(data: bytes | None) -> list[str]:
    report = ["## Ramdisk / initramfs"]
    if data is None:
        return report + ["- No in-bounds ramdisk section was available for inspection."]
    try:
        archive, compression = decompress_ramdisk(data)
        entries = cpio_entries(archive)
    except Exception as exc:  # Report a parser limitation without losing other image results.
        return report + [
            f"- Ramdisk compression: `{magic_label(data)}`.",
            f"- **Could not inspect CPIO contents:** `{safe_text(str(exc))}`.",
        ]

    report.append(f"- Compression: `{compression}`; decompressed size: `{len(archive)}` bytes.")
    report.append(f"- Parsed CPIO entries: `{len(entries)}`.")
    if not entries:
        return report + ["- No `newc` CPIO entries were recognized."]

    report.append("- CPIO path listing:")
    for entry in entries[:100]:
        file_type = entry["mode"] & 0o170000
        kind = {
            0o040000: "directory",
            0o100000: "file",
            0o120000: "symlink",
            0o020000: "character device",
            0o060000: "block device",
        }.get(file_type, "other")
        report.append(
            f"  - `{safe_text(entry['name'], 160)}` ({kind}, {len(entry['data'])} bytes)."
        )
    if len(entries) > 100:
        report.append(f"  - ... and {len(entries) - 100} more entries.")

    dev_entries = [e for e in entries if e["name"] == "dev" or e["name"].startswith("dev/")]
    dev_nodes = [e for e in dev_entries if (e["mode"] & 0o170000) in (0o020000, 0o060000)]
    report.append(f"- CPIO entries under `dev/`: `{len(dev_entries)}`; packaged character/block device nodes: `{len(dev_nodes)}`.")

    rc_or_fstab: list[tuple[str, bytes]] = []
    for entry in entries:
        name = entry["name"]
        base = name.rsplit("/", 1)[-1]
        if name.endswith(".rc") or base.startswith("fstab") or "/fstab" in name:
            rc_or_fstab.append((name, entry["data"]))
    report.append(f"- Init/RC/fstab files found: `{len(rc_or_fstab)}`.")
    for name, _ in rc_or_fstab[:35]:
        report.append(f"  - `{safe_text(name, 160)}`")
    if len(rc_or_fstab) > 35:
        report.append(f"  - ... and {len(rc_or_fstab) - 35} more files.")

    pattern = re.compile(
        r"(?i)(/dev\b|devtmpfs|tmpfs|first_stage_mount|fileencryption|wrappedkey|"
        r"metadata_encryption|\bice\b|ueventd|fstab|avb)"
    )
    matched: list[str] = []
    for name, content in rc_or_fstab:
        text = content.decode("utf-8", "replace")
        for line_number, line in enumerate(text.splitlines(), 1):
            if pattern.search(line):
                matched.append(f"{safe_text(name, 100)}:{line_number}: {safe_text(line, 700)}")
                if len(matched) >= 100:
                    break
        if len(matched) >= 100:
            break
    if matched:
        report.append("- Relevant `/dev`, tmpfs/devtmpfs, first-stage, AVB, and encryption lines:")
        report.append("```text")
        report.extend(matched)
        report.append("```")
    else:
        report.append("- No matching `/dev`, tmpfs/devtmpfs, first-stage, or fstab directives found in parsed RC/fstab files.")
    return report


def fdt_root_properties(blob: bytes) -> tuple[str, list[str]]:
    if len(blob) < 40 or blob[:4] != bytes.fromhex("d00dfeed"):
        return "", []
    total_size, struct_off, strings_off = struct.unpack_from(">III", blob, 4)
    strings_size = u32(blob, 32, ">")
    struct_size = u32(blob, 36, ">")
    if total_size > len(blob) or struct_off + struct_size > len(blob) or strings_off + strings_size > len(blob):
        return "", []
    strings = blob[strings_off:strings_off + strings_size]
    pos = struct_off
    end = struct_off + struct_size
    depth = 0
    model = ""
    compatibles: list[str] = []
    for _ in range(20000):
        if pos + 4 > end:
            break
        token = u32(blob, pos, ">")
        pos += 4
        if token == 1:  # FDT_BEGIN_NODE
            nul = blob.find(b"\0", pos, end)
            if nul < 0:
                break
            pos = align(nul + 1, 4)
            depth += 1
        elif token == 2:  # FDT_END_NODE
            depth = max(depth - 1, 0)
        elif token == 3:  # FDT_PROP
            if pos + 8 > end:
                break
            length = u32(blob, pos, ">")
            name_offset = u32(blob, pos + 4, ">")
            pos += 8
            value = blob[pos:pos + length]
            pos = align(pos + length, 4)
            if depth == 1 and name_offset < len(strings):
                name_end = strings.find(b"\0", name_offset)
                if name_end < 0:
                    continue
                prop_name = strings[name_offset:name_end].decode("ascii", "replace")
                if prop_name == "model":
                    model = decode_c_string(value)
                elif prop_name == "compatible":
                    compatibles = [safe_text(v, 160) for v in value.split(b"\0") if v]
        elif token == 4:  # FDT_NOP
            continue
        elif token == 9:  # FDT_END
            break
        else:
            break
    return model, compatibles


def parse_dtbo(data: bytes) -> list[str]:
    report = ["## DTBO table"]
    if len(data) < 32:
        return report + ["- `dtbo.img` is shorter than its 32-byte table header."]
    parsed: tuple[str, tuple[int, ...]] | None = None
    for endian in (">", "<"):
        fields = struct.unpack_from(endian + "8I", data, 0)
        magic, total, header_size, entry_size, count, entries_offset, page_size, version = fields
        if (magic == 0xD7B7AB1E and 32 <= header_size <= len(data)
                and 32 <= entry_size <= 256 and count <= 4096
                and entries_offset >= header_size
                and entries_offset + entry_size * count <= len(data)
                and 0 < total <= len(data)):
            parsed = endian, fields
            break
    if parsed is None:
        return report + [f"- Could not validate DT table header; magic: `{data[:4].hex()}`."]

    endian, fields = parsed
    magic, total, header_size, entry_size, count, entries_offset, page_size, version = fields
    report.append(
        f"- Header: total size `{total}`, header size `{header_size}`, entry size `{entry_size}`, "
        f"entries `{count}`, entries offset `{entries_offset}`, page size `{page_size}`, version `{version}`."
    )
    report.append(f"- Header field byte order parsed as `{ 'big-endian' if endian == '>' else 'little-endian' }`.")
    for i in range(count):
        offset = entries_offset + i * entry_size
        entry = struct.unpack_from(endian + "8I", data, offset)
        dt_size, dt_offset, board_id, revision, *custom = entry
        if dt_offset + dt_size > min(total, len(data)):
            report.append(f"- Entry `{i}` has out-of-bounds payload offset/size; skipped.")
            continue
        dtb = data[dt_offset:dt_offset + dt_size]
        model, compatibles = fdt_root_properties(dtb)
        compat_text = ", ".join(f"`{safe_text(v, 160)}`" for v in compatibles[:6]) or "not decoded"
        model_text = f"; model `{safe_text(model, 160)}`" if model else ""
        report.append(
            f"- Entry `{i}`: id `{board_id}`, rev `{revision}`, custom `{custom}`, "
            f"size `{dt_size}`, SHA-256 `{sha256(dtb)}`{model_text}; compatible: {compat_text}."
        )
    return report


def parse_vbmeta(data: bytes) -> list[str]:
    report = ["## AVB vbmeta"]
    if len(data) < 256 or not data.startswith(b"AVB0"):
        return report + [f"- Invalid or truncated AVB0 header; magic: `{data[:4].hex()}`."]
    major = u32(data, 4, ">")
    minor = u32(data, 8, ">")
    auth_size = u64(data, 12, ">")
    aux_size = u64(data, 20, ">")
    algorithm = u32(data, 28, ">")
    descriptors_offset = u64(data, 96, ">")
    descriptors_size = u64(data, 104, ">")
    rollback_index = u64(data, 112, ">")
    flags = u32(data, 120, ">")
    rollback_location = u32(data, 124, ">")
    release = decode_c_string(data[128:176])
    algorithms = {
        0: "NONE", 1: "SHA256_RSA2048", 2: "SHA256_RSA4096", 3: "SHA256_RSA8192",
        4: "SHA512_RSA2048", 5: "SHA512_RSA4096", 6: "SHA512_RSA8192",
    }
    flag_names = []
    if flags & 1:
        flag_names.append("HASHTREE_DISABLED")
    if flags & 2:
        flag_names.append("VERIFICATION_DISABLED")
    if flags & ~3:
        flag_names.append(f"UNKNOWN_BITS_0x{flags & ~3:x}")
    report.extend([
        f"- Image size: `{len(data)}` bytes; AVB required lib version `{major}.{minor}`.",
        f"- Authentication block: `{auth_size}` bytes; auxiliary block: `{aux_size}` bytes.",
        f"- Algorithm: `{algorithms.get(algorithm, f'unknown ({algorithm})')}`.",
        f"- Rollback index: `{rollback_index}`; rollback index location: `{rollback_location}`.",
        f"- Flags: `0x{flags:x}` ({', '.join(flag_names) if flag_names else 'none'}).",
        f"- Release string: `{safe_text(release, 160) or '(empty)'}`.",
        f"- Descriptor area: offset `{descriptors_offset}`, size `{descriptors_size}` within the auxiliary block.",
    ])
    base = 256 + auth_size + descriptors_offset
    end = base + descriptors_size
    if descriptors_size and end <= len(data):
        types = {0: "PROPERTY", 1: "HASHTREE", 2: "HASH", 3: "KERNEL_CMDLINE", 4: "CHAIN_PARTITION",
                 5: "VBMETA_SIGNATURE", 6: "PERSISTENT_DIGEST", 7: "PERSISTENT_VALUE"}
        counts: dict[str, int] = {}
        pos = base
        while pos + 16 <= end and len(counts) < 32:
            tag = u64(data, pos, ">")
            following = u64(data, pos + 8, ">")
            name = types.get(tag, f"UNKNOWN_{tag}")
            counts[name] = counts.get(name, 0) + 1
            if following > end - pos - 16:
                report.append("- Descriptor payload length exceeds the declared descriptor area; parsing stopped.")
                break
            pos += 16 + following
        if counts:
            report.append("- Descriptor types: " + ", ".join(f"`{k}` × {v}" for k, v in sorted(counts.items())) + ".")
    elif descriptors_size:
        report.append("- Descriptor area extends beyond the image; descriptor types were not parsed.")
    return report


def asset_inventory(root: Path) -> list[str]:
    report = ["## Artifact inventory"]
    for name in ASSETS:
        path = root / name
        if not path.is_file():
            report.append(f"- **Missing:** `{name}`.")
            continue
        data = path.read_bytes()
        report.append(f"- `{name}`: `{len(data)}` bytes; magic `{magic_label(data)}`; SHA-256 `{sha256(data)}`.")
    source = root / "SOURCE.txt"
    if source.exists():
        source_lines = source.read_text(errors="replace").splitlines()
        provenance = source_lines[1] if len(source_lines) > 1 else (source_lines[0] if source_lines else "")
        report.append("- Provenance: " + safe_text(provenance, 200) + ".")
    return report


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("asset_dir", type=Path)
    args = parser.parse_args()
    root = args.asset_dir
    lines = [
        "# LineageOS 22.2 Surya image audit",
        "",
        "Read-only structural inspection of the mirrored official 2026-12-14 assets.",
        "This report does not establish compatibility or prove that the custom 5.4.302 kernel boots.",
        "",
    ]
    lines.extend(asset_inventory(root))
    lines.append("")

    boot_path = root / "boot.img"
    ramdisk: bytes | None = None
    if boot_path.is_file():
        lines.append("## Android boot image")
        try:
            boot_lines, ramdisk, _embedded_dtb = parse_boot_image(boot_path.read_bytes())
            lines.extend(boot_lines)
        except Exception as exc:
            lines.append(f"- **Could not parse boot header:** `{safe_text(str(exc))}`.")
        lines.append("")
    else:
        lines.extend(["## Android boot image", "- `boot.img` is missing.", ""])
    lines.extend(ramdisk_report(ramdisk))
    lines.append("")

    dtbo_path = root / "dtbo.img"
    if dtbo_path.is_file():
        try:
            lines.extend(parse_dtbo(dtbo_path.read_bytes()))
        except Exception as exc:
            lines.extend(["## DTBO table", f"- **Could not parse DTBO:** `{safe_text(str(exc))}`."])
    else:
        lines.extend(["## DTBO table", "- `dtbo.img` is missing."])
    lines.append("")

    vbmeta_path = root / "vbmeta.img"
    if vbmeta_path.is_file():
        try:
            lines.extend(parse_vbmeta(vbmeta_path.read_bytes()))
        except Exception as exc:
            lines.extend(["## AVB vbmeta", f"- **Could not parse vbmeta:** `{safe_text(str(exc))}`."])
    else:
        lines.extend(["## AVB vbmeta", "- `vbmeta.img` is missing."])
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
