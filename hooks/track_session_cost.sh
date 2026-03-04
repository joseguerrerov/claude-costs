#!/usr/bin/env python3
# Claude Code SessionEnd hook — parses transcript and posts session cost to the tracker app.
# Reads hook input from stdin (JSON with session_id, transcript_path, cwd).

import json, sys, os, subprocess

TRACKER_URL = os.environ.get("CLAUDE_COST_TRACKER_URL", "http://localhost:9292/api/sessions")

hook_input = json.load(sys.stdin)

session_id = hook_input.get("session_id", "")
transcript_path = hook_input.get("transcript_path", "")
cwd = hook_input.get("cwd", "")

if not session_id or not transcript_path or not os.path.isfile(transcript_path):
    sys.exit(0)

# Extract repository name from cwd (last 2 path components, e.g. "aha/aha-app")
parts = cwd.rstrip("/").split("/")
repository = "/".join(parts[-2:]) if len(parts) >= 2 else cwd

model_usage = {}
branch = None
first_ts = None
last_ts = None
total_duration_ms = 0
billing_type = "unknown"

with open(transcript_path) as f:
    for line in f:
        try:
            entry = json.loads(line)
        except json.JSONDecodeError:
            continue

        # Track branch
        if entry.get("gitBranch") and not branch:
            branch = entry["gitBranch"]

        # Track timestamps
        ts = entry.get("timestamp")
        if ts:
            if not first_ts:
                first_ts = ts
            last_ts = ts

        # Accumulate duration from turn_duration entries
        if entry.get("subtype") == "turn_duration":
            total_duration_ms += entry.get("durationMs", 0)

        # Detect billing type from requestId prefix
        req_id = entry.get("requestId", "")
        if req_id and billing_type == "unknown":
            if "vrtx" in req_id:
                billing_type = "vertex"
            elif "bedrock" in req_id:
                billing_type = "bedrock"
            else:
                billing_type = "claude"

        # Aggregate token usage from assistant messages
        msg = entry.get("message", {})
        if not isinstance(msg, dict):
            continue
        usage = msg.get("usage")
        model = msg.get("model")
        if not usage or not model:
            continue

        if model not in model_usage:
            model_usage[model] = {
                "input_tokens": 0,
                "output_tokens": 0,
                "cache_read_tokens": 0,
                "cache_creation_tokens": 0,
            }

        m = model_usage[model]
        m["input_tokens"] += usage.get("input_tokens", 0)
        m["output_tokens"] += usage.get("output_tokens", 0)
        m["cache_read_tokens"] += usage.get("cache_read_input_tokens", 0)
        m["cache_creation_tokens"] += usage.get("cache_creation_input_tokens", 0)

if not model_usage:
    sys.exit(0)

# Find the dominant model (most output tokens)
dominant_model = max(model_usage.items(), key=lambda x: x[1]["output_tokens"])[0]

# Sum all tokens across models
totals = {"input_tokens": 0, "output_tokens": 0, "cache_read_tokens": 0, "cache_creation_tokens": 0}
for m in model_usage.values():
    for k in totals:
        totals[k] += m[k]

duration_seconds = total_duration_ms // 1000 if total_duration_ms > 0 else 0

payload = {
    "session_id": session_id,
    "repository": repository,
    "branch": branch or "",
    "model": dominant_model,
    "input_tokens": totals["input_tokens"],
    "output_tokens": totals["output_tokens"],
    "cache_read_tokens": totals["cache_read_tokens"],
    "cache_creation_tokens": totals["cache_creation_tokens"],
    "duration_seconds": duration_seconds,
    "started_at": first_ts or "",
    "billing_type": billing_type,
}

# Post to the tracker API
try:
    subprocess.run(
        ["curl", "-s", "-X", "POST", TRACKER_URL,
         "-H", "Content-Type: application/json",
         "-d", json.dumps(payload),
         "--connect-timeout", "2",
         "--max-time", "5"],
        capture_output=True,
        timeout=10,
    )
except Exception:
    pass
