#!/usr/bin/env bash
set -euo pipefail
backend="$(dirname "${BASH_SOURCE[0]}")/aurora-screenshot.py"
status=0
result=$(python3 "$backend" monitor) || status=$?
printf '%s' "$result" | python3 -c '
import json,subprocess,sys
try:
    data=json.load(sys.stdin)
except ValueError:
    data={"error":"The screenshot service did not respond. Try again."}
if data.get("error"):
    title="Screenshot saved; copy failed" if data.get("saved") else "Screenshot failed"
    subprocess.run(["notify-send","-a","Screenshot","-u","critical",title,data["error"]])
'
exit "$status"
