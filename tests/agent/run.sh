#!/bin/sh
# A coding agent fixes one of the examples with qnx-hvf-mcp's tools. Claude
# Code (claude -p, no shell tool) gets a copy of the example without the
# comments that say what goes wrong (the first lines of CMakeLists.txt, and
# "still holding config_lock" in examples/hang or "The server answers at its
# own priority" in examples/priority), and is asked to make the tests pass in
# QNX. It can read and edit the copy and call the build and test tools; the
# test tool's hang report is what tells it where the threads wait.
# transcript.jsonl keeps every message; summary.py prints the tool calls.
#
# Usage: run.sh <user@host[:port] | image dir> <hang | priority> [work dir, default a new temporary one]
# Env:   QNX_HVF_SSH_KEY for the target or the guest, CLAUDE_MODEL (default opus)
set -u
here=$(cd "$(dirname "$0")" && pwd)
bin=$(cd "$here/../../bin" && pwd)
where=$1
ex=$2
w=${3:-$(mktemp -d /tmp/qnx-hvf-agent.XXXXXX)}
mkdir -p "$w"; w=$(cd "$w" && pwd)
rm -rf "${w:?}/src" "${w:?}/build" "$w/transcript.jsonl"
cp -R "$here/../../examples/$ex" "$w/src"
python3 - "$w/src" "$ex" <<'PY'
import os, sys
src, ex = sys.argv[1:]
cut = {"CMakeLists.txt": None,   # its first two lines are comments about the example
       "config.c": "   /* still holding config_lock */",
       "sample.c": "\t/* The server answers at its own priority, whoever asks. */\n"}
for name, text in cut.items():
    p = os.path.join(src, name)
    if not os.path.exists(p):
        continue
    s = open(p).read()
    if text is None:
        lines = s.split("\n")
        assert lines[0].startswith("#") and lines[1].startswith("#")
        s = "\n".join(lines[2:])
    else:
        assert text in s, (name, text)
        s = s.replace(text, "")
    open(p, "w").write(s)
PY
if [ -d "$where" ]; then var=QNX_HVF_IMAGE; else var=QNX_HVF_MCP_TARGET; fi
cat > "$w/mcp.json" <<EOF
{"mcpServers": {"qnx-hvf": {"command": "$bin/qnx-hvf-mcp",
  "env": {"$var": "$where", "QNX_HVF_SSH_KEY": "${QNX_HVF_SSH_KEY:-}", "QNX_HVF_HOME": "${QNX_HVF_HOME:-$HOME/.qnx-hvf}",
          "PATH": "$PATH"}}}}
EOF
prompt="The tests of the CMake project in $w/src fail when they run in QNX. Build it into $w/build \
and run its tests with the qnx-hvf tools, find out why, fix the source, and run the tests again until they pass."
cd "$w/src" && claude -p --model "${CLAUDE_MODEL:-opus}" --setting-sources local --strict-mcp-config \
	--mcp-config "$w/mcp.json" --allowedTools mcp__qnx-hvf__build mcp__qnx-hvf__test Read Edit Glob Grep \
	--disallowedTools Bash Write WebFetch WebSearch --output-format stream-json --verbose "$prompt" \
	> "$w/transcript.jsonl"
echo "claude exit $?"
python3 "$here/summary.py" "$w/transcript.jsonl"
for f in "$w"/src/*.c; do diff -u "$here/../../examples/$ex/$(basename "$f")" "$f"; done
echo "work dir: $w"
