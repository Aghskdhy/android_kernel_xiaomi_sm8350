### AnyKernel3 installer for the Xiaomi Surya/Karna device family
## Installer framework: osm0sis @ xda-developers; see LICENSE.

### AnyKernel setup
properties() { '
kernel.string=Surya SDM Magpie kernel
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=surya
device.name2=karna
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

# The Surya/Karna device tree uses a single, non-slot boot partition.
# Preserve the installed ramdisk and boot-image compression format.
BLOCK=/dev/block/bootdevice/by-name/boot;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# Import the pinned AnyKernel3 framework (DO NOT REMOVE).
. tools/ak3-core.sh;

# The builder replaces this token with the SHA-256 of the audited Surya DTB.
# Refuse packages whose DTB payload is missing or has changed.
EXPECTED_DTB_SHA256=__SURYA_DTB_SHA256__;
if [ ! -s "$AKHOME/dtb" ]; then
  abort "Package is missing the Surya DTB; refusing to write boot.";
fi;
dtb_checksum=$("$BIN/busybox" sha256sum "$AKHOME/dtb" 2>/dev/null) ||
  abort "Cannot verify packaged DTB checksum; refusing to write boot.";
dtb_checksum=${dtb_checksum%% *};
if [ "$dtb_checksum" != "$EXPECTED_DTB_SHA256" ]; then
  abort "Packaged DTB checksum is not the audited Surya DTB; refusing to write boot.";
fi;

# This candidate replaces the boot image's embedded DTB but deliberately does
# not flash DTBO. Proceed only with the exact, audited LineageOS 22.2
# 2026-12-14 DTBO image whose selector metadata was checked against this DTB.
DTBO_BLOCK=/dev/block/bootdevice/by-name/dtbo;
EXPECTED_DTBO_SHA256=a1f93d2abd0ded5fafb73a3109c3544caf604751cffda63336c3213fffc3cfb4;
if [ ! -r "$DTBO_BLOCK" ]; then
  abort "Cannot read the DTBO partition; refusing to replace boot DTB.";
fi;
dtbo_checksum=$("$BIN/busybox" sha256sum "$DTBO_BLOCK" 2>/dev/null) ||
  abort "Cannot verify DTBO partition checksum; refusing to replace boot DTB.";
dtbo_checksum=${dtbo_checksum%% *};
if [ "$dtbo_checksum" != "$EXPECTED_DTBO_SHA256" ]; then
  abort "DTBO does not match audited LineageOS 22.2 2026-12-14 image; refusing to install.";
fi;

dump_boot;
# Surya's official boot image uses Android header v2 with an embedded DTB.
# The AnyKernel core only replaces that component if it extracted one; abort
# rather than silently writing a kernel-only image if the DTB was not found.
if [ ! -s "$SPLITIMG/dtb" ]; then
  abort "Could not extract the boot image DTB; refusing to write a kernel-only image.";
fi;
write_boot;
