#!/bin/sh
# Build and run the decoder test on an Apple Silicon Mac (or any arm64 host
# with clang). The header under test is the one patch 0004 adds to QEMU.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT
awk '/^\+\+\+ b\/target\/arm\/hvf\/hvf-noisv.h/ { f = 1; next } f && /^diff / { f = 0 }
     f && /^@@/ { next } f && /^\+/ { print substr($0, 2) }' \
	"$here"/../../qemu/0004-*.patch > "$work/hvf-noisv.h"
[ -s "$work/hvf-noisv.h" ] || { echo "hvf-noisv.h not found in patch 0004" >&2; exit 1; }
cc -arch arm64 -std=gnu11 -Wall -Wextra -I"$work" -o "$work/test_noisv" "$here/test_noisv.c" "$here/insns.s"
"$work/test_noisv"
