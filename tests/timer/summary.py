"""Summarise run.sh output: one row per variant, ranges over the runs."""
import json, statistics, sys
rows = {}
for line in open(sys.argv[1]):
    r = json.loads(line)
    rows.setdefault(r["variant"], []).append(r)
names = {"halt": "WFI halts, main loop wakes (0001-0004)", "sleep": "+ 0005 (default)",
         "qos": "+ 0005, QEMU_HVF_LATENCY_QOS=1", "timing": "+ 0005, --timing",
         "spin": "WFI as a no-op (vCPUs never sleep)"}
def rng(vals, fmt):
    lo, hi = min(vals), max(vals)
    return fmt.format(lo) if lo == hi else (fmt + "-" + fmt).format(lo, hi)
print("| QEMU | Median lateness, per run | Missed periods per run | QEMU CPU | Host load |")
print("|---|---|---|---|---|")
for v, rs in rows.items():
    p50 = [r["result"]["late_us_p50"] for r in rs]
    miss = [r["result"]["missed"] for r in rs]
    cpu = [100.0 * r["qemu_cpu_s"] / r["wall_s"] for r in rs]
    load = [r["load_before"] for r in rs] + [r["load_after"] for r in rs]
    print(f"| {names.get(v, v)} | {rng(p50, '{:.0f}')} µs (median {statistics.median(p50):.0f}) | "
          f"{rng(miss, '{:,}')} of {rs[0]['result']['cycles']:,} | {rng(cpu, '{:.0f}')}% | {rng(load, '{:.0f}')} |")
