#!/bin/sh
# qnx-hvf ctest --inversions on five tests that all pass (src/): one whose
# thread at priority 30 waits 300 ms for a server at priority 10 that a thread
# at priority 20 keeps off its CPU, three that do not wait that way, and the
# first again with a budget of its own (ENVIRONMENT QNX_HVF_INVERSIONS). Build
# them for QNX, run them a number of rounds, one test at a time, and count
# with check.py the rounds in which the check said what each source expects.
#
# Usage: run.sh <image dir | user@host[:port]> [rounds, default 5] [work dir, default a new temporary one]
# Env:   QNX_HVF_SSH_KEY for a target (as for qnx-hvf ctest --target)
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
if [ -d "$1" ]; then where=$(cd "$1" && pwd); else where="--target $1"; fi
rounds=${2:-5}
w=${3:-$(mktemp -d /tmp/qnx-hvf-inversions.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build" "$w"/round-*.txt
cp -R "$here/src" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }

i=1
while [ "$i" -le "$rounds" ]; do
	echo "== round $i"
	# shellcheck disable=SC2086
	# -j4 as a project would pass it: with --inversions qnx-hvf drops it.
	"$hvf" ctest $where "$w/build" --inversions 50 -j4 > "$w/round-$i.txt" 2>&1
	echo "ctest exit $?"
	i=$((i + 1))
done
python3 "$here/check.py" "$w/src" "$w"/round-*.txt
echo "the ctest output of each round: $w/round-*.txt"
