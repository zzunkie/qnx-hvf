#!/bin/sh
# Build a QEMU for running QNX 8.0 aarch64 on an Apple Silicon Mac with
# hardware virtualisation (HVF). Only qemu-system-aarch64 is built, into
# <dir>/install; the Homebrew QEMU is left alone.
#
# Patches on top of QEMU 11.1.3:
#   0001, 0002  upstream commits 92cb7e0 and e0c49c0 (QEMU master, 2026-11-02):
#               advertise the GIC system-register interface in
#               ID_AA64PFR0_EL1 when the in-kernel GIC is used.
#   0003        the same with kernel-irqchip=off (userspace GICv3). QNX's
#               startup code reads that field, and with 0 it looks for a
#               memory-mapped GIC CPU interface that a GICv3 does not have.
#   0004        emulate MMIO loads and stores that abort without ISV
#               (writeback forms, register pairs), which QNX's startup code
#               uses on GIC registers. Decoder in hvf-noisv.h, unit test in
#               ../tests/noisv/.
#   0005        in WFI, sleep on the vCPU thread until the guest timer
#               deadline instead of waiting for the main loop, whose timeouts
#               macOS rounds up to whole milliseconds.
#   0006        local switches for timing work (QEMU_HVF_WFI_SPIN_US,
#               QEMU_HVF_LATENCY_QOS, ...); off unless set.
#
# Usage: build.sh <work dir>     (needs Xcode CLT, ninja, glib, pixman, libslirp)
# Features qnx-hvf does not use are left out, so the binary needs only glib,
# pixman and libslirp from Homebrew besides macOS.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
dir=$1
ver=11.1.3
sum=5a8289c7940dc77d3873c81a6c29ba3afe1446fc9d36e77fa1658cdbecb84b22
mkdir -p "$dir" && cd "$dir"
[ -f qemu-$ver.tar.xz ] || curl -fL -o qemu-$ver.tar.xz https://download.qemu.org/qemu-$ver.tar.xz
echo "$sum  qemu-$ver.tar.xz" | shasum -a 256 -c -
rm -rf "qemu-$ver" && tar xf qemu-$ver.tar.xz
cd qemu-$ver
for p in "$here"/000*.patch; do patch -p1 < "$p"; done
mkdir build && cd build
../configure --prefix="$dir/install" --target-list=aarch64-softmmu \
	--disable-docs --disable-gtk --disable-sdl --disable-cocoa --disable-vnc \
	--disable-tools --disable-guest-agent --disable-pvg --enable-slirp \
	--disable-capstone --disable-gnutls --disable-png --disable-zstd --disable-libusb \
	--disable-libssh --disable-curl --disable-curses --disable-auth-pam --disable-bzip2 \
	--disable-gcrypt --disable-nettle
make -j"$(sysctl -n hw.ncpu)"
make install
"$dir/install/bin/qemu-system-aarch64" --version | head -1
