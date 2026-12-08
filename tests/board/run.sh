#!/bin/sh
# qnx-hvf ctest --target on a QNX 8.0 aarch64 board reached over ssh, such as
# a Raspberry Pi 4 running QNX's quick start target image. The tests of
# tests/kinds run there from copies with --hang 5, and check.py counts the
# rounds each report got right. The board needs root login over ssh with the
# key in QNX_HVF_SSH_KEY.
#
# Usage: run.sh <user@host[:port]> [rounds, default 5] [work dir, default a new temporary one]
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
kinds=$here/../kinds
target=$1
rounds=${2:-5}
w=${3:-$(mktemp -d /tmp/qnx-hvf-board.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build" "$w"/round-*.txt

host=${target%:*}; port=22
[ "$host" = "$target" ] || port=${target##*:}
key=${QNX_HVF_SSH_KEY:-}
ssh_t() {
	ssh -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
		-o BatchMode=yes ${key:+-i "${key%.pub}"} "$host" "$@"
}
u=$(ssh_t uname -a) || { echo "no ssh login to $host on port $port"; exit 2; }
echo "target: $u"
ssh_t pidin info | head -1

cp -R "$kinds/src" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }
i=1
while [ "$i" -le "$rounds" ]; do
	echo "== round $i"
	"$hvf" ctest --target "$target" "$w/build" --hang 5 > "$w/round-$i.txt" 2>&1
	echo "ctest exit $?"
	i=$((i + 1))
done
python3 "$kinds/check.py" "$w/src" "$w"/round-*.txt
python3 "$kinds/receivers.py" $(find "$w/build" -name trace.txt)
echo "the ctest output of each round: $w/round-*.txt"
