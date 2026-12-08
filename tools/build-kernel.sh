#!/bin/bash
# Builds a RoverOS kernel from kernel/NAME/ (kernel.conf, its patches and
# config) in a Debian trixie container, with clang. Writes
#   OUTDIR/linux-rover-NAME-KERNELRELEASE-bBUILD.tar.gz  and  .sha256
# laid out as the root it unpacks into: boot/vmlinuz (Image.gz),
# boot/dtbs/..., boot/config-KERNELRELEASE and usr/lib/modules/KERNELRELEASE/.
# The image build unpacks it like a postmarketOS kernel package.
#
# Usage: tools/build-kernel.sh NAME OUTDIR    (e.g. alioth out-kernel)
set -euo pipefail

if [ "${1:-}" = --inside ]; then
  name=$2
  # shellcheck source=kernel/alioth/kernel.conf
  . "/repo/kernel/$name/kernel.conf"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends make gcc libc6-dev clang lld llvm \
    bc bison flex libssl-dev libelf-dev python3 perl kmod cpio zstd dwarves \
    curl ca-certificates patch >/dev/null
  mkdir -p /build/src
  cd /build
  curl -fsSL -o src.tar.gz "$KERNEL_SRC_URL"
  echo "$KERNEL_SRC_SHA256  src.tar.gz" | sha256sum -c --quiet
  tar -xzf src.tar.gz -C src --strip-components=1
  cd src
  for p in "${KERNEL_PATCHES[@]}"; do
    patch -p1 -s -i "/repo/kernel/$name/$p"
  done
  cp "/repo/kernel/$name/config" .config

  # Fixed build stamps: the tree's newest file date, not the clock.
  SOURCE_DATE_EPOCH=$(stat -c %Y Makefile)
  export SOURCE_DATE_EPOCH ARCH=arm64 LLVM=1 \
    KBUILD_BUILD_TIMESTAMP="$(date -u -d "@$SOURCE_DATE_EPOCH")" \
    KBUILD_BUILD_USER=rover KBUILD_BUILD_HOST=roveros KBUILD_BUILD_VERSION=$KERNEL_BUILD
  make -s olddefconfig
  # The config was made with another clang; show what this one changed,
  # leaving out the compiler's own version and feature probes.
  echo "build-kernel: config changes from olddefconfig:"
  diff <(grep -vE '^CONFIG_(CC_|CLANG_|LD_|AS_|RUSTC_|TOOLS_SUPPORT_|PAHOLE_)' "/repo/kernel/$name/config") \
    <(grep -vE '^CONFIG_(CC_|CLANG_|LD_|AS_|RUSTC_|TOOLS_SUPPORT_|PAHOLE_)' .config) || true
  nice -n 10 make -j4 Image.gz modules dtbs
  kver=$(make -s kernelrelease)

  pkg=/build/pkg
  make -s modules_install INSTALL_MOD_PATH="$pkg/usr" INSTALL_MOD_STRIP=1
  rm -f "$pkg/usr/lib/modules/$kver/build" "$pkg/usr/lib/modules/$kver/source"
  install -D -m644 arch/arm64/boot/Image.gz "$pkg/boot/vmlinuz"
  install -D -m644 .config "$pkg/boot/config-$kver"
  for dtb in "${KERNEL_DTBS[@]}"; do
    install -D -m644 "arch/arm64/boot/dts/$dtb" "$pkg/boot/dtbs/$dtb"
  done
  file=linux-rover-$name-$kver-b$KERNEL_BUILD.tar.gz
  tar -C "$pkg" --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$SOURCE_DATE_EPOCH" -cf - . | gzip -9 -n >"/out/$file"
  (cd /out && sha256sum "$file" >"$file.sha256")
  echo "build-kernel: /out/$file ($kver)"
  exit 0
fi

repo=$(cd "$(dirname "$0")/.." && pwd)
name=${1:?usage: tools/build-kernel.sh NAME OUTDIR}
out=$(realpath -m "${2:?usage: tools/build-kernel.sh NAME OUTDIR}")
[ -f "$repo/kernel/$name/kernel.conf" ] || { echo "build-kernel: no kernel/$name/kernel.conf" >&2; exit 1; }
mkdir -p "$out"
# Off this host when a batch slot can take it (fleet-job, machine AGENTS.md "Heavy jobs"): the repo's
# git-visible files go to the slot, the build runs there in the same container, and the package comes back.
# fleet-job exits 3 when no slot took the build in time; it then runs here. ROVER_BUILD_LOCAL=1 forces local.
if [ -z "${ROVER_BUILD_LOCAL:-}" ] && [ -z "${DOCKER_HOST:-}" ] && command -v fleet-job >/dev/null; then
  rel=.fleet-kernel-out
  rm -rf -- "${repo:?}/$rel"
  rc=0
  fleet-job run --dir "$repo" --role "${FLEET_JOB_ROLE:-rover}" --name "kernel-$name" --cpu 4 --mem 2 --needs docker --out "$rel" \
    --wait-max 10m -- env ROVER_BUILD_LOCAL=1 tools/build-kernel.sh "$name" "$rel" || rc=$?
  if [ "$rc" -ne 3 ]; then
    if [ "$rc" -eq 0 ]; then mv -- "$repo/$rel"/* "$out"/; fi
    rm -rf -- "${repo:?}/$rel"
    exit "$rc"
  fi
  echo "build-kernel: no batch slot free; building here" >&2
fi
# The build tree (several GB) stays in the container and goes with it.
# Four CPUs: the build host is shared, and a full-width build stalls it.
docker run --rm --cpus 4 -v "$repo:/repo:ro" -v "$out:/out" debian:trixie \
  /repo/tools/build-kernel.sh --inside "$name"
