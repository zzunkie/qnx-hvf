"""The tool calls of a claude -p stream-json transcript, in order, each with
the head of its result, then the agent's last message.

    python3 summary.py transcript.jsonl
"""
import json
import sys

calls, results, last, model = [], {}, "", ""
for line in open(sys.argv[1]):
    try:
        m = json.loads(line)
    except ValueError:
        continue
    if m.get("type") == "system" and m.get("subtype") == "init":
        model = m.get("model", "")
    msg = m.get("message") or {}
    for c in msg.get("content") or [] if isinstance(msg.get("content"), list) else []:
        if c.get("type") == "tool_use":
            calls.append((c["id"], c["name"], c.get("input", {})))
        elif c.get("type") == "tool_result":
            body = c.get("content")
            if isinstance(body, list):
                body = "\n".join(x.get("text", "") for x in body if isinstance(x, dict))
            results[c["tool_use_id"]] = body or ""
        elif c.get("type") == "text" and m.get("type") == "assistant":
            last = c["text"]
    if m.get("type") == "result":
        last = m.get("result") or last
print(f"model: {model}, {len(calls)} tool calls")
for i, (cid, name, inp) in enumerate(calls, 1):
    args = {k: v for k, v in inp.items() if k not in ("old_string", "new_string", "content")}
    print(f"\n[{i}] {name} {json.dumps(args)}")
    if name.endswith("Edit"):
        print("  - " + inp.get("old_string", "").replace("\n", "\n  - "))
        print("  + " + inp.get("new_string", "").replace("\n", "\n  + "))
    r = results.get(cid, "")
    keep = [l for l in r.splitlines() if l.startswith(("qnx-hvf:", "  ", "1", "2", "100%", "50%", "ctest exit", "report pages"))
            or "Test #" in l or "tests passed" in l] if name.startswith("mcp__") else r.splitlines()[:3]
    for l in keep[:40]:
        print("    " + l)
print("\nlast message:\n" + last)
