#!/usr/bin/env python3
"""Check qnx-hvf ctest --inversions output against what each test of
tests/inversions/src says about itself, and print one row per test with the
rounds it got right.

  check.py <src dir> <ctest output>...

Each source's comments say what must come out for it:
  expect: <regex>      a line of its output matches ({P} is the test's pid),
                       and the test is failed for it
  expect-not: <regex>  no line of its output matches, and the test passes
"""
import os
import re
import sys


def spec(path):
    s = {"expect": [], "not": [], "what": ""}
    what = []   # the comment's first lines, up to its first expect line
    for line in open(path):
        m = re.match(r"\s*\*\s*(expect|expect-not):\s*(.*)$", line)
        if m:
            s["expect" if m.group(1) == "expect" else "not"].append(m.group(2))
        elif not s["expect"] and not s["not"] and line.strip() != "*/":
            what.append(re.sub(r"^(/\*|\s*\*/?)\s*", "", line).strip())
    s["what"] = " ".join(w for w in what if w)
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
    pid = next((m.group(1) for l in out for m in [re.search(r"qnx-hvf: (\d+)/\d+ \(", l)] if m), r"\d+")
    for e in s["expect"]:
        rx = re.compile(e.replace("{P}", pid))
        if not any(rx.search(l) for l in out):
            return f"missing: {e}"
    for e in s["not"]:
        rx = re.compile(e.replace("{P}", pid))
        if any(rx.search(l) for l in out):
            return f"unexpected: {e}"
    if s["expect"] and "Passed" in status:
        return "passed, though it has an inversion"
    if not s["expect"] and "Passed" not in status:
        return f"failed: {status.strip()}"
    return None


def main(argv):
    src, outs = argv[0], argv[1:]
    specs = {f[:-2]: spec(os.path.join(src, f)) for f in sorted(os.listdir(src)) if f.endswith(".c")}
    runs = [blocks(open(o, errors="replace").read()) for o in outs]
    total = right = 0
    print(f"{'test':<24} {'right':>7}  what it does")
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
        print(f"{name:<24} {f'{ok}/{len(runs)}':>7}  {s['what']}")
        for n in notes:
            print(f"{'':<34}{n}")
    print(f"{'all':<24} {f'{right}/{total}':>7}")
    return 0 if right == total else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
