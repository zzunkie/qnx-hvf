#!/usr/bin/env python3
"""Check qnx-hvf ctest --hang output against what each test of tests/kinds/src
says about itself, and print one row per test with the rounds it got right.

  check.py <src dir> <ctest output>...

Each source's comments say what must come out for it:
  passes               the test passes (it must not be stopped)
  expect: <regex>      a line of its report matches ({P} is the test's pid,
                       {C} any pid)
  expect-not: <regex>  no line of its report matches
and "stuck" marks each line a thread must be shown waiting at (file:line in
the report). A stopped test must be reported as stopped.
"""
import os
import re
import sys


def spec(path):
    s = {"passes": False, "expect": [], "not": [], "stuck": [], "what": ""}
    name = os.path.basename(path)
    lines = open(path).read().splitlines()
    what = []   # the comment's first lines, up to its first expect/passes line
    for line in lines:
        line = re.sub(r"^(/\*|\s*\*/?)\s*", "", line).strip()
        if re.match(r"(expect|expect-not):|passes$", line) or not line:
            break
        what.append(line)
    s["what"] = " ".join(what)
    for n, line in enumerate(lines, 1):
        m = re.match(r"\s*\*\s*(expect|expect-not):\s*(.*)$", line)
        if m:
            s["expect" if m.group(1) == "expect" else "not"].append(m.group(2))
        elif re.match(r"\s*\*\s*passes\s*$", line):
            s["passes"] = True
        if "/* stuck */" in line:
            s["stuck"].append(f"{name}:{n}")
    return s


def blocks(text):
    """test name -> (status line, its output lines)"""
    res, cur = {}, None
    for line in text.splitlines():
        m = re.match(r"\s*\d+/\d+ Test\s+#\d+: (\S+) \.+\s*(.*)$", line)
        if m:
            cur = m.group(1)
            res[cur] = (m.group(2), [])
        elif re.match(r"\s*Start\s+\d+:", line) or re.match(r"\d+% tests passed", line):
            cur = None
        elif cur:
            res[cur][1].append(line)
    return res


def verdict(s, status, out):
    """None if right, else what was wrong."""
    stopped = [l for l in out if "was still running after" in l]
    if s["passes"]:
        return None if status.startswith("Passed") and not stopped else f"not passed: {status}"
    if not stopped:
        return f"not stopped: {status}"
    rows = [l for l in out if re.match(r"\s+\d+ ", l)]
    if not rows:
        return "no threads listed"
    pid = rows[0].split()[0]

    def rx(r):
        return re.compile(r.replace("{P}", re.escape(pid)).replace("{C}", r"\d+"))
    for r in s["expect"]:
        if not any(rx(r).search(l) for l in out):
            return f"missing: {r}"
    for r in s["not"]:
        hit = next((l for l in out if rx(r).search(l)), None)
        if hit:
            return f"unexpected: {hit.strip()}"
    for where in s["stuck"]:
        if not any(re.search(re.escape(where) + r"\b", l) for l in rows):
            return f"no thread shown at {where}"
    return None


def main(argv):
    src, outs = argv[0], argv[1:]
    specs = {f[:-2]: spec(os.path.join(src, f)) for f in sorted(os.listdir(src)) if f.endswith(".c")}
    runs = [blocks(open(o, errors="replace").read()) for o in outs]
    total = right = 0
    print(f"{'test':<20} {'right':>7}  what it does")
    for name, s in specs.items():
        ok, notes = 0, []
        for i, r in enumerate(runs, 1):
            if name not in r:
                notes.append(f"round {i}: not run")
                continue
            v = verdict(s, *r[name])
            if v:
                notes.append(f"round {i}: {v}")
            else:
                ok += 1
        total += len(runs)
        right += ok
        print(f"{name:<20} {f'{ok}/{len(runs)}':>7}  {s['what']}")
        for n in notes:
            print(f"{'':<30}{n}")
    print(f"{'all':<20} {f'{right}/{total}':>7}")
    return 0 if right == total else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
