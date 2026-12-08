# Target: Xiaomi POCO F3 (codename alioth, Snapdragon 870, SM8250). Model
# M2012K11AG. The Redmi K40 (M2012K11AC) is the same phone for China; not
# the "POCO F3 GT" (ares, MediaTek). Sourced by image/build.sh.
#
# Boot chain, as the community postmarketOS port: the stock bootloader loads
# an Android boot image (kernel with its device tree appended, Debian's
# initramfs, the command line) from boot_b; the RoverOS image is written to
# userdata, where the initramfs finds it (rover-nested). No U-Boot, no EFI
# partition. Slot b must be marked as booted successfully, or the bootloader
# falls back to slot a after a few boots: qbootctl.service does it.
#
# The kernel is RoverOS's own build of kernel/alioth/ (tools/build-kernel.sh),
# published as a release asset of this repository. Firmware: the phone's own
# from the community firmware repository, the rest from postmarketOS (Nura)
# v26.06 and Alpine v3.24. The SDX55 modem needs services RoverOS does not
# have yet: no mobile data.

PMOS=https://mirror.postmarketos.org/postmarketos/v26.06/aarch64
ALPINE=https://dl-cdn.alpinelinux.org/alpine/v3.24
KERNEL=https://github.com/jerryfane/roveros/releases/download/kernel-alioth-7.2.0-b1

TARGET_BOOT=android
TARGET_PACKAGES=(qbootctl)

# "URL SHA256" per package, extracted into the root in this order.
TARGET_APKS=(
  "$KERNEL/linux-rover-alioth-7.2.0-b1.tar.gz bc05b29d310687123f455828c4654b2b66362a06ed3ced2ae9f646e1377f17ca"
  "$PMOS/firmware-qcom-adreno-a650-20260110-r1.apk 23e315fb35e97938f589482530c4fadee252f28ec49a9ba99ca22597ad142ad1"
  "$PMOS/bootmac-0.7.1-r0.apk 27f54cc838228869dce78b7a83d05e76e6a3a8d53cb0b7f276353281ab2302a8"
  "$PMOS/bootmac-systemd-0.7.1-r0.apk 439deaa4faa34e0a0700b39b152997b470c25226db50c82017118773148c8355"
  "$ALPINE/main/aarch64/linux-firmware-ath11k-20260519-r0.apk 382562acaceea7e7764a72459f007ff6ff43abd5d3ddb5dcffc0ad40c33c981e"
  "$ALPINE/main/aarch64/linux-firmware-qca-20260519-r0.apk 6b3a815e06afe10aed121f3815bb15930f5bb76d6c45a5f96d86cc019293f63a"
)
# "URL SHA256 PATH..." per source archive: only these paths, under its top
# directory, are extracted into the root. The phone's firmware (GPU, DSPs,
# touchscreen, speaker amplifiers), as postmarketOS's firmware-xiaomi-alioth.
TARGET_ARCHIVES=(
  "https://github.com/N1kroks/firmware-xiaomi-alioth/archive/95dfcdf6b154c00af3e093db82015cda90f4299a.tar.gz de81343b6aee5ea0a0393409a8c7b834f8909af4c7100a9b46c78a578b981b7b lib/firmware"
)

TARGET_DTBS=(qcom/sm8250-xiaomi-alioth.dtb)

# Android boot image as the community port's deviceinfo (Sucharek233/
# pmaports-alioth 355bc813): header version 0 (the bootloader reads the
# device tree appended to the kernel), page size and load addresses.
TARGET_BOOTIMG_HEADER=0
TARGET_BOOTIMG_PAGESIZE=4096
TARGET_BOOTIMG_BASE=0x00000000
TARGET_BOOTIMG_KERNEL_OFFSET=0x00008000
TARGET_BOOTIMG_RAMDISK_OFFSET=0x01000000
TARGET_BOOTIMG_TAGS_OFFSET=0x00000100

# 1080x2400 screen; scale 3 lays HerdrUp out at 360 logical px.
TARGET_SCALE=3

# UFS storage uses 4096-byte sectors.
TARGET_SECTOR_SIZE=4096
TARGET_ESP_SIZE_MB=0
# mhi_pci_generic would start the modem before anything can load its
# firmware; the community port defers it the same way.
TARGET_CMDLINE="root=LABEL=rover-root ro quiet modprobe.blacklist=mhi_pci_generic"
