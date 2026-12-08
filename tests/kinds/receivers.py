#!/usr/bin/env python3
"""Check how qnx-hvf-hang names the thread that received a message when it
has no REC_MESSAGE to go by, on every message in saved kernel traces
(traceprinter text, the trace.txt of each <test>.hang directory), not only
the tests' own.

  receivers.py <trace.txt>...

After a SND_MESSAGE, qnx-hvf-hang takes the server thread that runs next on
that CPU ("run"), or else a server thread the kernel makes ready there
("ready"), leaving out threads that were already ready before the send.
The thread that later logs the REC_MESSAGE with the same server pid and
rcvid is the one that received the message; this counts, for "run" and for
"ready", how often that is the thread the rule named.
"""
import re
import sys

EV = re.compile(r"t:0x[0-9a-f]+ CPU:(\d+) (\w+)\s*:(\w+)\s+(.*)")


def check(path, tot):
    running, sent, named, ready = {}, {}, {}, set()
    for line in open(path, errors="replace"):
        m = EV.match(line)
        if not m:
            continue
        cpu, cls, what, args = m.groups()
        a = dict(re.findall(r"(\w+):(0x[0-9a-f]+|\d+)", args))
        if cls == "THREAD" and "tid" in a:
            p, tid = int(a["pid"]), int(a["tid"])
            if what == "THRUNNING":
                running[cpu] = (p, tid)
                if cpu in sent:
                    srv, before = sent.pop(cpu)
                    if srv[0] == p and (p, tid) not in before:
                        named[srv] = ((p, tid), "run")
                ready.discard((p, tid))
            elif what == "THREADY":
                if cpu in sent:
                    srv, before = sent[cpu]
                    if srv[0] == p and srv not in named:
                        named[srv] = ((p, tid), "ready")
                ready.add((p, tid))
        elif cls == "COMM" and "pid" in a and cpu in running:
            srv = (int(a["pid"]), a.get("rcvid"))
            if what == "SND_MESSAGE":
                sent[cpu] = (srv, {r for r in ready if r[0] == srv[0]})
                named.pop(srv, None)
            elif what == "REC_MESSAGE" and srv in named:
                t, how = named.pop(srv)
                tot[how, t == running[cpu]] += 1


def main(paths):
    tot = {(h, s): 0 for h in ("run", "ready") for s in (True, False)}
    for p in paths:
        check(p, tot)
    for how in ("run", "ready"):
        n = tot[how, True] + tot[how, False]
        print(f'"{how}": {n} messages, the named thread logged the REC_MESSAGE for {tot[how, True]}'
              + (f" ({100 * tot[how, True] / n:.2f}%)" if n else ""))
    print(f"{len(paths)} traces")


if __name__ == "__main__":
    main(sys.argv[1:])
