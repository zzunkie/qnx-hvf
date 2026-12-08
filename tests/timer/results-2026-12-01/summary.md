| QEMU | Median lateness, per run | Missed periods per run | QEMU CPU | Host load |
|---|---|---|---|---|
| WFI halts, main loop wakes (0001-0004) | 671-809 µs (median 798) | 6,369-6,779 of 14,000 | 4-7% | 2-3 |
| + 0005 (default) | 345-359 µs (median 345) | 2-138 of 14,000 | 3-7% | 4-5 |
| + 0005, QEMU_HVF_LATENCY_QOS=1 | 216-232 µs (median 231) | 13-160 of 14,000 | 4-7% | 2-3 |
| + 0005, --timing | 14-16 µs (median 14) | 2-82 of 14,000 | 7-18% | 3-4 |
| WFI as a no-op (vCPUs never sleep) | 18-21 µs (median 18) | 1-141 of 14,000 | 328-391% | 4-5 |
