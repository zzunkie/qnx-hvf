#!/bin/sh
# Compare QEMU's WFI handling under HVF with a 1 kHz SCHED_FIFO thread in the
# guest (timer_lateness.c). For each variant below, boot the image with
# qnx-hvf run, run timer-lateness RUNS times for SECS seconds, and record the
# QEMU process's CPU time and the host's 1-minute load around each run.
#
#   halt     patches 0001-0004 only in effect: WFI halts, the main loop wakes
#            the vCPU (QEMU_HVF_WFI_HALT=1)
#   sleep    patch 0005, the default: the vCPU thread sleeps until the guest
#            timer deadline
#   qos      0005 with the latency QoS tier (QEMU_HVF_LATENCY_QOS=1)
#   timing   qnx-hvf run --timing: latency tier, wait out the last 200 us
#   spin     WFI as a no-op, vCPUs never sleep (QEMU_HVF_WFI_SPIN=1)
#
# Usage: run.sh <image dir> <out dir> [runs, default 5] [seconds, default 14]
# Env:   MAX_LOAD=<n>: before each variant, wait until the 1-minute load is
#        below n (up to WAIT_MAX seconds, default 21600); VARIANTS to pick some.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
hvf=$here/../../bin/qnx-hvf
img=$1; out=$2; runs=${3:-5}; secs=${4:-14}
mkdir -p "$out"; out=$(cd "$out" && pwd)
port=${QNX_HVF_PORT:-2222}
imgabs=$(cd "$img" && pwd)
trap 'pkill -f "$imgabs/output/ifs.bin" 2>/dev/null || true' EXIT INT TERM
load() { sysctl -n vm.loadavg | awk '{print $2}'; }
cpu_s() { ps -o time= -p "$1" | awk -F: '{ if (NF == 3) print $1*3600 + $2*60 + $3; else print $1*60 + $2 }'; }

(cd "$here" && "$hvf" cc timer-lateness timer_lateness.c >/dev/null)
{
	echo "date $(date '+%Y-%m-%d %H:%M %Z')"
	echo "host $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) cores, macOS $(sw_vers -productVersion)"
	echo "runs $runs x $secs s per variant, 1000 Hz, priority 60, 4 vCPUs"
} > "$out/host.txt"
: > "$out/runs.jsonl"
for v in ${VARIANTS:-halt sleep qos timing spin}; do
	case $v in
		halt) env="QEMU_HVF_WFI_HALT=1" ;;
		sleep) env= ;;
		qos) env="QEMU_HVF_LATENCY_QOS=1" ;;
		timing) env="QEMU_HVF_LATENCY_QOS=1 QEMU_HVF_WFI_SPIN_US=200" ;;
		spin) env="QEMU_HVF_WFI_SPIN=1" ;;
		*) echo "unknown variant $v" >&2; exit 2 ;;
	esac
	if [ -n "${MAX_LOAD:-}" ]; then
		waited=0
		while [ "$(load | awk -v m="$MAX_LOAD" '{print ($1 < m)}')" != 1 ]; do
			[ "$waited" -ge "${WAIT_MAX:-21600}" ] && { echo "host never got below load $MAX_LOAD" >&2; exit 3; }
			sleep 60; waited=$((waited + 60))
		done
	fi
	# shellcheck disable=SC2086
	env $env "$hvf" run "$img" --ssh-port "$port" < /dev/null > "$out/console-$v.txt" 2>&1 &
	i=0; until QNX_HVF_PORT=$port "$hvf" ssh "$port" true 2>/dev/null; do
		i=$((i + 1)); [ $i -ge 90 ] && { echo "guest did not come up ($v)" >&2; exit 4; }; sleep 2
	done
	sleep 5   # let the guest finish starting its services
	qpid=$(pgrep -f "$imgabs/output/ifs.bin" | head -1)
	r=1
	while [ $r -le "$runs" ]; do
		l0=$(load); c0=$(cpu_s "$qpid"); t0=$(date +%s)
		res=$(cd "$here" && QNX_HVF_PORT=$port "$hvf" exec ./timer-lateness -s "$secs" < /dev/null) ||
			{ echo "run $r of $v failed" >&2; exit 5; }
		t1=$(date +%s); c1=$(cpu_s "$qpid"); l1=$(load)
		cpu=$(awk -v a="$c0" -v b="$c1" 'BEGIN { printf "%.2f", b - a }')
		echo "{\"variant\": \"$v\", \"run\": $r, \"result\": $res, \"qemu_cpu_s\": $cpu, \"wall_s\": $((t1 - t0)), \"load_before\": $l0, \"load_after\": $l1}" >> "$out/runs.jsonl"
		r=$((r + 1))
	done
	kill "$qpid" 2>/dev/null || true
	sleep 3
done
python3 "$here/summary.py" "$out/runs.jsonl" | tee "$out/summary.md"
