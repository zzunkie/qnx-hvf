#!/bin/sh
# qnx-hvf ctest --hang on examples/priority: build the sample service and its
# test for QNX, run it in the guest with a 5 s limit (test_sample does not
# finish, and qnx-hvf prints the priority inversion), then apply the fix (a
# channel that passes the caller's priority on to the server) and run it again.
#
# Usage: run.sh <image dir> [work dir, default a new temporary one]
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$(cd "$1" && pwd)
w=${2:-$(mktemp -d /tmp/qnx-hvf-priority.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build"
cp -R "$here/../../examples/priority" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }

echo "== as written"
"$hvf" ctest "$img" "$w/build" --hang 5; echo "ctest exit $?"

# The fix: a channel without _NTO_CHF_FIXED_PRIORITY, so the server runs at
# the priority of the thread whose message it handles.
python3 - "$w/src/sample.c" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = ('\t/* The server answers at its own priority, whoever asks. */\n'
       '\tchid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY);\n')
new = ('\t/* The server answers at the priority of whoever asks. */\n'
       '\tchid = ChannelCreate(0);\n')
assert old in s
open(p, "w").write(s.replace(old, new))
PY
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }
echo "== with the fix"
"$hvf" ctest "$img" "$w/build" --hang 5; echo "ctest exit $?"
