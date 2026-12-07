# Target: virtual arm64 machine (qemu virt), booted directly by qemu with
# tools/run-vm.sh. Sourced by image/build.sh.

TARGET_BOOT=qemu
TARGET_PACKAGES=(linux-image-arm64)
# Kernel packages from postmarketOS/Alpine: none, Debian's kernel is used.
TARGET_APKS=()

# 720x1560 screen; scale 2 lays HerdrUp out at 360 logical px.
TARGET_SCALE=2
# wlroots renderer for cage (default: wlroots' choice). The VM's virtio-gpu
# output gets no new frames from cage with the GLES renderer on Mesa's
# kms_swrast: HerdrUp draws, but the screen keeps its first frame (gitmoot
# thread 537809). pixman presents. Phones keep the GPU renderer.
TARGET_RENDERER=pixman

# Plain 512-byte sectors, no EFI partition: qemu loads the kernel itself.
TARGET_SECTOR_SIZE=512
TARGET_ESP_SIZE_MB=0
# dummy_hcd gives the VM a USB device controller with its own host side, so
# the network-over-USB path (udev rule, gadget, firewall, SSH) is tested too.
TARGET_CMDLINE="root=LABEL=rover-root ro console=ttyAMA0 modules-load=dummy_hcd"
