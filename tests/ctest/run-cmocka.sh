#!/bin/sh
# Build cmocka 2.0.3 and its own test suite for QNX 8.0 aarch64 (qnx-hvf cmake,
# in the SDP container), then run the suite with ctest on this Mac; every test
# program runs in the HVF guest through qnx-hvf exec. ctest writes a JUnit
# report to <work dir>/build/junit.xml.
#
# Usage: run-cmocka.sh <image dir> <work dir> [--fixed] [--coverage]
#   --fixed     apply cmocka-symbolvalue.patch first (see README.md)
#   --coverage  build with gcov counters (in <work dir>/build-cov) and write
#               coverage.xml (Cobertura), coverage.txt and coverage/index.html
set -eu
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
[ $# -ge 2 ] || { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
img=$1; work=$2; shift 2
fixed=; cov=
for a in "$@"; do
	case $a in
		--fixed) fixed=1 ;;
		--coverage) cov=1 ;;
		*) echo "unknown option $a" >&2; exit 2 ;;
	esac
done
mkdir -p "$work"; work=$(cd "$work" && pwd)

if [ ! -d "$work/cmocka" ]; then
	LC_ALL=C git -c advice.detachedHead=false clone -q --depth 1 --branch cmocka-2.0.3 \
		https://gitlab.com/cmocka/cmocka.git "$work/cmocka"
fi
git -C "$work/cmocka" checkout -q -- .
if [ -n "$fixed" ]; then
	git -C "$work/cmocka" apply "$here/results-2026-12-02/cmocka-symbolvalue.patch"
fi

build=$work/build; cflags=-D_QNX_SOURCE; ldflags=
if [ -n "$cov" ]; then
	# qcc passes gcc's coverage options through (it has no --coverage).
	build=$work/build-cov; cflags="$cflags -fprofile-arcs -ftest-coverage"; ldflags=-fprofile-arcs
fi
"$hvf" cmake "$work/cmocka" "$build" \
	-DUNIT_TESTING=ON -DBUILD_SHARED_LIBS=OFF "-DCMAKE_C_FLAGS=$cflags" "-DCMAKE_EXE_LINKER_FLAGS=$ldflags"
# cmocka's tests set these per test; exec passes them on to the guest.
QNX_HVF_PASS_ENV='CMOCKA_MESSAGE_OUTPUT CMOCKA_ERROR_OUTPUT CMOCKA_TEST_FILTER CMOCKA_SKIP_FILTER CMOCKA_TEST_ABORT CMOCKA_XML_FILE' \
	"$hvf" ctest "$img" "$build" ${cov:+--coverage} -j4 --output-junit junit.xml
