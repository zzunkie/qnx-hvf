#!/bin/sh
# Package the QEMU that build.sh made, for `qnx-hvf qemu --download`:
#   qemu-11.1.3-hvf-macos-arm64.tar.gz   bin/qemu-system-aarch64, QEMU's licence
#                                        files and a note on the source
#   qemu-11.1.3-hvf-src.tar.xz           the corresponding source: QEMU 11.1.3
#                                        with patches 0001-0006 applied
# and print their SHA-256 sums. The binary needs glib, pixman and libslirp
# from Homebrew; nothing under share/qemu is used by qnx-hvf.
#
# Usage: package.sh <work dir given to build.sh> <out dir>
set -eu
dir=$(cd "$1" && pwd); out=$2
mkdir -p "$out"; out=$(cd "$out" && pwd)
src=$dir/qemu-11.1.3
stage=$(mktemp -d /tmp/qemu-pkg.XXXXXX)
trap 'rm -rf "${stage:?}"' EXIT
mkdir -p "$stage/qemu-hvf/bin"
cp "$dir/install/bin/qemu-system-aarch64" "$stage/qemu-hvf/bin/"
cp "$src/COPYING" "$src/COPYING.LIB" "$src/LICENSE" "$stage/qemu-hvf/"
cat > "$stage/qemu-hvf/SOURCE.txt" <<TXT
qemu-system-aarch64 built from QEMU 11.1.3 (https://download.qemu.org/qemu-11.1.3.tar.xz)
with the patches in qnx-hvf's qemu/ directory, configured by qemu/build.sh.
The corresponding source is qemu-11.1.3-hvf-src.tar.xz, published next to
this archive. QEMU is licensed under the GPL version 2; see COPYING and LICENSE.
TXT
tar -C "$stage" -czf "$out/qemu-11.1.3-hvf-macos-arm64.tar.gz" qemu-hvf
tar -C "$dir" --exclude 'qemu-11.1.3/build' --exclude '.git' --exclude '__pycache__' --exclude '.wraplock' \
	-cJf "$out/qemu-11.1.3-hvf-src.tar.xz" qemu-11.1.3
cd "$out" && shasum -a 256 qemu-11.1.3-hvf-macos-arm64.tar.gz qemu-11.1.3-hvf-src.tar.xz
