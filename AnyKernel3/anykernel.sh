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

dump_boot;
write_boot;
