#!/bin/sh
# Check qnx-hvf run --share: boot the image with a fresh directory shared, then
# in the guest, through QNX's fs-nfs3 and bin/qnx-hvf-nfsd, write, append,
# rename across directories, symlink, chmod, set a time, remove a tree, and
# run a program from the share; rebuild that program on the Mac and run it
# again. Each check prints ok or FAIL; the exit status is the number of FAILs.
#
# Usage: run.sh <image dir> [work dir, default a new temporary one]
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$(cd "$1" && pwd)
d=${2:-$(mktemp -d /tmp/qnx-hvf-share.XXXXXX)}
mkdir -p "$d"; d=$(cd "$d" && pwd)
port=${QNX_HVF_PORT:-2222}
"$hvf" ssh "$port" true 2>/dev/null && { echo "a guest already answers on port $port; stop it first" >&2; exit 2; }

printf '#include <stdio.h>\nint main(void) { puts("version %s"); return 0; }\n' 1 > "$d/v.c"
(cd "$d" && "$hvf" cc v v.c >/dev/null) || exit 2
"$hvf" run "$img" --ssh-port "$port" --share "$d" < /dev/null > "$d/console.txt" 2>&1 &
runner=$!
trap 'pkill -P $runner 2>/dev/null; kill $runner 2>/dev/null || true' EXIT INT TERM
i=0; until grep -q 'qnx-hvf: shared with\|could not mount' "$d/console.txt" 2>/dev/null; do
	i=$((i + 1)); [ $i -ge 120 ] && { echo "the guest did not come up (console: $d/console.txt)" >&2; exit 2; }; sleep 2
done

fails=0
check() { # check <what> <expected output> <guest command>
	got=$("$hvf" ssh "$port" "cd '$d' && $3" 2>&1 | tr '\n' ' ' | sed 's/ $//')
	if [ "$got" = "$2" ]; then echo "ok    $1"; else echo "FAIL  $1: got '$got', expected '$2'"; fails=$((fails + 1)); fi
}
mac() { # mac <what> <expected> <command on this Mac>
	got=$(cd "$d" && eval "$3" 2>&1 | tr '\n' ' ' | sed 's/ $//')
	if [ "$got" = "$2" ]; then echo "ok    $1"; else echo "FAIL  $1: got '$got', expected '$2'"; fails=$((fails + 1)); fi
}

check "guest sees the Mac file"            "1"            "grep -c version v.c"
check "write and append in the guest"      "one two"      "echo one > a.txt && echo two >> a.txt && cat a.txt"
mac   "the Mac reads what the guest wrote" "one two"      "cat a.txt"
check "rename into a new subdirectory"     "one two"      "mkdir -p sub/deep && mv a.txt sub/deep/b.txt && cat sub/deep/b.txt"
check "symlink and read through it"        "one two"      "ln -s sub/deep/b.txt link && cat link && rm link"
check "chmod"                              "-rw-------"   "chmod 600 sub/deep/b.txt && ls -l sub/deep/b.txt | cut -c1-10"
check "set a file time"                    "2020"         "touch -t 202001010000 sub/deep/b.txt && ls -l sub/deep/b.txt | awk '{print substr(\$6,1,4)}'"
check "2.5 MB file written in 64 KiB blocks" "2621440"    "dd if=/dev/zero of=big bs=64k count=40 2>/dev/null && ls -l big | awk '{print \$5}'"
check "remove a tree right after using it" "gone"         "rm -r sub big && { [ -e sub ] || echo gone; }"
check "run a program from the share"       "version 1"    "./v"
printf '#include <stdio.h>\nint main(void) { puts("version %s"); return 0; }\n' 2 > "$d/v.c"
(cd "$d" && "$hvf" cc v v.c >/dev/null) || exit 2
check "run it again after a rebuild on the Mac" "version 2" "./v"
echo "$fails failed"
exit "$fails"
