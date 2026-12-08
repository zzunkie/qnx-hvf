#!/bin/sh
# qnx-hvf ctest --target on a QNX system that qnx-hvf did not start: the same
# QNX 8.0 aarch64 image, booted by Ubuntu 24.04's own QEMU (software
# emulation, no HVF and none of our patches) in a Linux container, and reached
# over ssh on a port of this Mac. The tests of tests/kinds run there from
# copies with --hang 5, and check.py counts the rounds each report got right.
# With QNX_HVF_TARGET_SUITE=inversions, the tests of tests/inversions run
# instead, with --inversions 50.
#
# Usage: run.sh <image dir> [rounds, default 1] [work dir, default a new temporary one]
# Env:   QNX_HVF_TARGET_PORT  the Mac port for the target's ssh (default 2230)
#        QNX_HVF_TARGET_SUITE kinds (default) or inversions
set -u
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$(cd "$1" && pwd)
rounds=${2:-1}
w=${3:-$(mktemp -d /tmp/qnx-hvf-target.XXXXXX)}
port=${QNX_HVF_TARGET_PORT:-2230}
name=qnx-hvf-linux-target
mkdir -p "$w/vm"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build" "$w"/round-*.txt
# The target gets its own copy of the disk.
cp "$img/output/ifs.bin" "$img/output/disk-qemu" "$w/vm/"
docker build -q --platform linux/arm64 -t "$name" "$here" > /dev/null || exit 2
docker rm -f "$name" > /dev/null 2>&1
docker run -d --rm --name "$name" --platform linux/arm64 -p "127.0.0.1:$port:2222" -v "$w/vm:/vm" "$name" \
	qemu-system-aarch64 -M virt,gic-version=3 -accel tcg -cpu max -smp 4 -m 2G -display none -no-reboot \
	-serial file:/vm/console.txt -kernel /vm/ifs.bin \
	-drive file=/vm/disk-qemu,format=raw,if=none,id=drv0 -device virtio-blk-device,drive=drv0 \
	-netdev user,id=net0,hostfwd=tcp::2222-:22 -device virtio-net-device,netdev=net0 \
	-object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-device,rng=rng0 > /dev/null || exit 2
trap 'docker stop "$name" > /dev/null 2>&1' EXIT INT TERM
echo "target: $(docker exec "$name" qemu-system-aarch64 --version | head -1), TCG, in a Linux container"
key=${QNX_HVF_SSH_KEY:-}
i=0
until ssh -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
	-o BatchMode=yes ${key:+-i "${key%.pub}"} root@127.0.0.1 true 2> /dev/null; do
	i=$((i + 1)); [ $i -ge 150 ] && { echo "no ssh login to the target after 10 minutes"; tail -5 "$w/vm/console.txt"; exit 2; }
	sleep 4
done
echo "target: $(ssh -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
	-o BatchMode=yes ${key:+-i "${key%.pub}"} root@127.0.0.1 uname -a)"

suite=${QNX_HVF_TARGET_SUITE:-kinds}
case $suite in
	kinds) opt="--hang 5" ;;
	inversions) opt="--inversions 50" ;;
	*) echo "QNX_HVF_TARGET_SUITE: kinds or inversions"; exit 2 ;;
esac
cp -R "$here/../$suite/src" "$w/src"
"$hvf" cmake "$w/src" "$w/build" > "$w/cmake.txt" 2>&1 || { cat "$w/cmake.txt"; exit 2; }
i=1
while [ "$i" -le "$rounds" ]; do
	echo "== round $i"
	# shellcheck disable=SC2086
	"$hvf" ctest --target "root@127.0.0.1:$port" "$w/build" $opt > "$w/round-$i.txt" 2>&1
	echo "ctest exit $?"
	i=$((i + 1))
done
python3 "$here/../$suite/check.py" "$w/src" "$w"/round-*.txt
echo "the ctest output of each round: $w/round-*.txt"
