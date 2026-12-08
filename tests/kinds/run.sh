#!/bin/sh
# qnx-hvf ctest --hang on tests that hang in nine different ways and five
# that do not (src/): build them for QNX, run them in the guest with a 5 s
# limit for a number of rounds, one test at a time, and count with check.py
# the rounds in which the report says what each source expects.
#
# Usage: run.sh <image dir> [rounds, default 5] [work dir, default a new temporary one]
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$(cd "$1" && pwd)
rounds=${2:-5}
w=${3:-$(mktemp -d /tmp/qnx-hvf-kinds.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build" "$w"/round-*.txt
cp -R "$here/src" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }

i=1
while [ "$i" -le "$rounds" ]; do
	echo "== round $i"
	"$hvf" ctest "$img" "$w/build" --hang 5 > "$w/round-$i.txt" 2>&1
	echo "ctest exit $?"
	i=$((i + 1))
done
python3 "$here/check.py" "$w/src" "$w"/round-*.txt
echo "the ctest output of each round: $w/round-*.txt"
