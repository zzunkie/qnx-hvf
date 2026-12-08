#!/bin/sh
# qnx-hvf ctest --hang on examples/hang: build the config service and its two
# tests for QNX, run them in the guest with a 5 s limit (test_reload hangs and
# qnx-hvf prints where each thread waits), then apply the fix (release the
# config lock before telling the logger) and run them again.
#
# Usage: run.sh <image dir> [work dir, default a new temporary one]
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$(cd "$1" && pwd)
w=${2:-$(mktemp -d /tmp/qnx-hvf-hang.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build"
cp -R "$here/../../examples/hang" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }

echo "== as written"
"$hvf" ctest "$img" "$w/build" --hang 5; echo "ctest exit $?"

# The fix: unlock first, then tell the logger.
python3 - "$w/src/config.c" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = ('\tMsgSend(log_coid, "config reloaded", 16, NULL, 0);   /* still holding config_lock */\n'
       '\tpthread_mutex_unlock(&config_lock);\n')
new = '\tpthread_mutex_unlock(&config_lock);\n\tMsgSend(log_coid, "config reloaded", 16, NULL, 0);\n'
assert old in s
open(p, "w").write(s.replace(old, new))
PY
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }
echo "== with the fix"
"$hvf" ctest "$img" "$w/build" --hang 5; echo "ctest exit $?"
