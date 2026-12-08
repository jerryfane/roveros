#!/bin/bash
# Checks a phone image's structure without the phone: the partition table at
# the target's sector size, the boot files (the EFI partition's, or the
# Android boot image), and that the root and the initramfs hold the target's
# kernel, modules and early firmware. It cannot tell whether the phone boots.
#
# Usage: tools/check-phone-image.sh OUTDIR TARGET    (e.g. out-sweet sweet)
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath "${1:?usage: tools/check-phone-image.sh OUTDIR TARGET}")
target=${2:?usage: tools/check-phone-image.sh OUTDIR TARGET}

docker run --rm -v "$repo/image:/image:ro" -v "$out:/out:ro" -e TARGET="$target" \
  debian:trixie bash -c '
set -euo pipefail
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  python3-minimal mtools e2fsprogs initramfs-tools-core zstd cpio mkbootimg >/dev/null
. /image/targets/$TARGET.sh
fail() { echo "check: FAIL: $*" >&2; exit 1; }
cd /tmp
(cd /out && sha256sum -c --quiet SHA256SUMS) || fail "SHA256SUMS"

# Partition table: name start_bytes size_bytes, read at the target sector size.
python3 - /out/rover.img "$TARGET_SECTOR_SIZE" >parts <<"EOF"
import struct, sys
path, sector = sys.argv[1], int(sys.argv[2])
f = open(path, "rb")
f.seek(sector)
h = f.read(92)
assert h[:8] == b"EFI PART", "no GPT header at this sector size"
lba, n, size = struct.unpack("<QII", h[72:88])
f.seek(lba * sector)
for _ in range(n):
    e = f.read(size)
    if e[:16] == bytes(16):
        continue
    first, last = struct.unpack("<QQ", e[32:48])
    name = e[56:128].decode("utf-16-le").rstrip("\0")
    print(name, first * sector, (last - first + 1) * sector)
EOF
cat parts
part() { awk -v n="$1" "\$1==n {print \$2, \$3}" parts; }
extract() { read -r off len <<<"$(part "$1")"; [ -n "${off:-}" ] || fail "no $1 partition"
  dd if=/out/rover.img of="$2" bs=1M iflag=skip_bytes,count_bytes skip="$off" count="$len" status=none; }
extract rover-root root.ext4
part rover-data | grep -q . || fail "no rover-data partition"

case "$TARGET_BOOT" in
efi)
  extract rover-boot boot.fat
  export MTOOLS_SKIP_CHECK=1
  for f in EFI/BOOT/BOOTAA64.EFI loader/loader.conf loader/entries/rover.conf vmlinuz initrd.img "${TARGET_DTBS[@]/#/dtbs/}"; do
    mdir -i boot.fat "::/$f" >/dev/null 2>&1 || fail "EFI partition lacks $f"
  done
  for spec in "${TARGET_UBOOTS[@]}"; do
    read -r panel _ <<<"$spec"
    [ -s "/out/u-boot-$panel.img" ] || fail "no u-boot-$panel.img"
    echo "u-boot: u-boot-$panel.img"
  done
  mtype -i boot.fat ::/loader/entries/rover.conf
  mcopy -i boot.fat ::/initrd.img initrd.img
  ;;
android)
  # What the stock bootloader reads: the target header version, page size,
  # load addresses and command line, and the compressed kernel with the
  # device tree appended.
  [ -z "$(part rover-boot)" ] || fail "an Android boot target has no EFI partition"
  unpack_bootimg --boot_img /out/boot.img --out bootimg >bootimg.txt || fail "boot.img does not unpack"
  cat bootimg.txt
  grep -qx "boot magic: ANDROID!" bootimg.txt || fail "boot.img is not an Android boot image"
  declare -A arg
  set -- "${TARGET_BOOTIMG_ARGS[@]}"
  while [ $# -ge 2 ]; do arg[${1#--}]=$2; shift 2; done
  addr() { printf "0x%08x" $((arg[base] + arg[$1])); }
  for want in "boot image header version: ${arg[header_version]}" "page size: ${arg[pagesize]}" \
    "kernel load address: $(addr kernel_offset)" "ramdisk load address: $(addr ramdisk_offset)" \
    "kernel tags load address: $(addr tags_offset)" "command line args: $TARGET_CMDLINE"; do
    grep -qxF "$want" bootimg.txt || fail "boot.img header lacks \"$want\""
  done
  [ "$(head -c2 bootimg/kernel | od -An -tx1 | tr -d " ")" = 1f8b ] || fail "boot.img kernel is not gzip-compressed"
  debugfs -R "dump /boot/dtbs/${TARGET_DTBS[0]} dtb" root.ext4 2>/dev/null
  [ -s dtb ] || fail "root lacks /boot/dtbs/${TARGET_DTBS[0]}"
  tail -c "$(stat -c %s dtb)" bootimg/kernel | cmp -s - dtb || fail "boot.img kernel does not end with ${TARGET_DTBS[0]}"
  echo "boot.img: kernel with ${TARGET_DTBS[0]} appended"
  cp bootimg/ramdisk initrd.img
  # Without the successful-boot mark the bootloader falls back to slot a.
  mkdir units && debugfs -R "rdump /etc/systemd/system units" root.ext4 2>/dev/null
  wanted=$(find units -path "*.wants/qbootctl.service")
  [ -n "$wanted" ] || fail "qbootctl.service is not enabled"
  echo "qbootctl.service: enabled ($wanted)"
  ;;
*) fail "unknown TARGET_BOOT $TARGET_BOOT" ;;
esac

kver=$(debugfs -R "ls -p /usr/lib/modules" root.ext4 2>/dev/null | awk -F/ "\$6 !~ /^\\.\\.?\$/ && \$6 != \"\" {print \$6}")
[ "$(echo "$kver" | wc -l)" = 1 ] && [ -n "$kver" ] || fail "expected one kernel in /usr/lib/modules, got: $kver"
echo "kernel: $kver"
for f in /opt/herdrup/herdrup /usr/lib/modules/$kver/modules.dep /etc/rover/kiosk.env; do
  debugfs -R "stat $f" root.ext4 2>/dev/null | grep -q "^Inode:" || fail "root lacks $f"
done
# Every systemd unit a udev rule asks for must exist (name@.service for
# templates).
debugfs -R "rdump /usr/lib/udev/rules.d /tmp" root.ext4 2>/dev/null
for want in $(grep -ohE "SYSTEMD_WANTS\}\+?=\"[^\"]+\"" /tmp/rules.d/*.rules | cut -d\" -f2 | tr " " "\n" | sort -u); do
  unit=$want
  case "$want" in *@*.service) unit="${want%%@*}@.service" ;; esac
  debugfs -R "stat /usr/lib/systemd/system/$unit" root.ext4 2>/dev/null | grep -q "^Inode:" ||
    fail "udev wants $want but the root lacks $unit"
  echo "udev unit: $want"
done
debugfs -R "cat /etc/rover/kiosk.env" root.ext4 2>/dev/null | grep -qx "ROVER_SCALE=$TARGET_SCALE" || fail "kiosk.env ROVER_SCALE"

mkdir ird && unmkinitramfs initrd.img ird
ls ird/main >/dev/null 2>&1 && ird=ird/main || ird=ird
[ -d "$ird/usr/lib/modules/$kver" ] || [ -d "$ird/lib/modules/$kver" ] || fail "initramfs lacks modules for $kver"
[ -x "$ird/scripts/init-bottom/rover-data" ] || fail "initramfs lacks rover-data"
for list in $(debugfs -R "ls -p /usr/share/rover/initramfs-files" root.ext4 2>/dev/null | awk -F/ "\$6 ~ /\\.files\$/ {print \$6}"); do
  debugfs -R "cat /usr/share/rover/initramfs-files/$list" root.ext4 2>/dev/null | while read -r line; do
    case $line in ""|"#"*) continue ;; esac
    f=${line#*:}
    [ -e "$ird$f" ] || [ -e "$ird${f#/usr}" ] || fail "initramfs lacks $f"
    echo "early firmware: $f"
  done
done
echo "check: PASS ($TARGET)"
'
