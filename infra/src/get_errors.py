"""get_errors: AgentCore Gateway tool that summarizes recent ERROR lines of orders-api.

Gateway sends the tool arguments as the event, for example {"minutes": 60}.
The tool name arrives as "<target>___get_errors" in the client context; this tool has one job, so it ignores it.
"""
import collections
import os
import time

import boto3

logs = boto3.client("logs")
LOG_GROUP = os.environ["TARGET_LOG_GROUP"]


def lambda_handler(event, context):
    minutes = int((event or {}).get("minutes", 60))
    minutes = max(1, min(minutes, 24 * 60))
    start = int((time.time() - minutes * 60) * 1000)

    # FilterLogEvents can return partial pages, oldest first: follow nextToken so the newest errors are not missed
    events, token = [], None
    while len(events) < 1000:
        kwargs = {"logGroupName": LOG_GROUP, "startTime": start, "filterPattern": "ERROR"}
        if token:
            kwargs["nextToken"] = token
        resp = logs.filter_log_events(**kwargs)
        events.extend(resp.get("events", []))
        token = resp.get("nextToken")
        if not token:
            break
    lines = [e["message"].strip()[:300] for e in events]
    top = collections.Counter(lines).most_common(5)

    # Recovery signal: an old error burst should not make a fixed service look broken
    last_ts = max((e["timestamp"] for e in events), default=None)
    minutes_since_last = round((time.time() * 1000 - last_ts) / 60000, 1) if last_ts else None
    recent_errors = sum(1 for e in events if e["timestamp"] >= (time.time() - 5 * 60) * 1000)

    return {
        "log_group": LOG_GROUP,
        "window_minutes": minutes,
        "error_count": len(lines),
        "errors_last_5_minutes": recent_errors,
        "minutes_since_last_error": minutes_since_last,
        "status_hint": "recovering: no errors in the last 5 minutes" if lines and recent_errors == 0 else ("failing" if lines else "healthy"),
        "top_errors": [{"message": m, "count": c} for m, c in top],
    }
