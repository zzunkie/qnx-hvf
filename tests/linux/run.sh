#!/bin/sh
# qnx-hvf on a Linux host: the tests of tests/inversions and tests/kinds (as in
# tests/board) run on a QNX 8.0 aarch64 target from an x86_64 Ubuntu 22.04
# container that holds SDP 8.0 for Linux (the image docker/Dockerfile
# describes, with the SDP at /root/qnx800). Inside it qnx-hvf finds a Linux
# host with the SDP installed (QNX_SDP=/root/qnx800) and runs cmake, the
# builds, gdb and traceprinter there, without Docker. The target is reached
# through relay.py on this Mac, since a board on a link-local address answers
# only the Mac's own network interface.
#
# Usage: run.sh <user@host[:port]> [rounds, default 5] [work dir, default a new temporary one]
# Env:   QNX_HVF_SSH_KEY for the target; QNX_SDP, QNX_LICENSE and QNX_HVF_IMAGE
#        as for qnx-hvf (the SDP volume, the license, the container image)
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$(cd "$here/../.." && pwd)
target=$1
rounds=${2:-5}
w=${3:-$(mktemp -d /tmp/qnx-hvf-linux.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/inversions" "${w:?}/kinds"
mkdir -p "$w/inversions" "$w/kinds"
host=${target%:*}; port=22
[ "$host" = "$target" ] || port=${target##*:}
key=${QNX_HVF_SSH_KEY:?set it to the public key the target takes, as for qnx-hvf ctest --target}

python3 "$here/relay.py" "${host#*@}" "$port" > "$w/relay.port" &
relay=$!
trap 'kill $relay 2>/dev/null' EXIT INT TERM
i=0; until [ -s "$w/relay.port" ]; do i=$((i + 1)); [ $i -ge 50 ] && { echo "relay did not start"; exit 2; }; sleep 0.1; done
rport=$(cat "$w/relay.port")

docker run --rm --platform linux/amd64 \
	-v "${QNX_SDP:-qnx800-sdp}:/root/qnx800" -v "${QNX_LICENSE:-$HOME/.qnx}:/root/.qnx" \
	-v "$hvf:$hvf:ro" -v "$w:$w" -v "$(dirname "$key"):/keys:ro" \
	-e QNX_SDP=/root/qnx800 -e QNX_HVF_SSH_KEY="/keys/$(basename "$key")" \
	"${QNX_HVF_IMAGE:-qnx-hvf-host}" sh -c '
		hvf=$1 w=$2 t=$3 rounds=$4
		echo "host: $(uname -sm), $(. /etc/os-release && echo "$PRETTY_NAME")"
		"$hvf/bin/qnx-hvf" doctor
		"$hvf/tests/inversions/run.sh" "$t" "$rounds" "$w/inversions"
		"$hvf/tests/board/run.sh" "$t" "$rounds" "$w/kinds"' sh "$hvf" "$w" "${host%@*}@host.docker.internal:$rport" "$rounds"
