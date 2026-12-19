"""Chat with the harness from the terminal. Fallback for the Agent Inspector.

Usage:
  python scripts/ask.py "Why is orders-api failing?"
  python scripts/ask.py --new "Open a GitHub issue for this bug"   # new session

Needs a recent boto3 (with invoke_harness):  pip install -U boto3
The session id is kept in .session so follow-up questions share context.
"""
import argparse
import json
import pathlib
import subprocess
import sys
import uuid

import boto3

HERE = pathlib.Path(__file__).resolve().parent.parent
SESSION_FILE = HERE / ".session"


def tf_output(name: str) -> str:
    return subprocess.check_output(["terraform", f"-chdir={HERE}", "output", "-raw", name], text=True).strip()


def session_id(new: bool) -> str:
    if new or not SESSION_FILE.exists():
        sid = f"demo-{uuid.uuid4().hex}"  # at least 33 characters
        SESSION_FILE.write_text(sid)
    return SESSION_FILE.read_text().strip()


def print_event(event, in_result: bool = False) -> None:
    """Print text deltas, tool calls and a short tool-result summary from the stream."""
    if isinstance(event, dict):
        for key, val in event.items():
            if key in ("text", "delta") and isinstance(val, str):
                if in_result:
                    short = val if len(val) <= 160 else val[:160] + "..."
                    print(f"\n[result] {short}\n", flush=True)
                else:
                    print(val, end="", flush=True)
            elif key in ("toolUse", "tool_use") and isinstance(val, dict):
                if val.get("name"):  # tool call starts
                    print(f"\n[tool] {val['name'].split('___')[-1]}", end="", flush=True)
                if val.get("input") not in (None, {}, ""):  # arguments arrive as a later chunk
                    print(f" {val['input']}", end="", flush=True)
            elif key in ("toolResult", "tool_result"):
                print_event(val, in_result=True)
            else:
                print_event(val, in_result)
    elif isinstance(event, list):
        for item in event:
            print_event(item, in_result)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("prompt")
    ap.add_argument("--new", action="store_true", help="start a new session")
    ap.add_argument("--region", default="us-east-1")
    args = ap.parse_args()

    client = boto3.client("bedrock-agentcore", region_name=args.region)
    resp = client.invoke_harness(
        harnessArn=tf_output("harness_arn"),
        runtimeSessionId=session_id(args.new),
        messages=[{"role": "user", "content": [{"text": args.prompt}]}],
    )

    streamed = False
    for key, val in resp.items():
        if key == "ResponseMetadata":
            continue
        if hasattr(val, "__iter__") and not isinstance(val, (str, bytes, dict, list)):
            for event in val:
                print_event(event)
            streamed = True
    if not streamed:
        print(json.dumps({k: v for k, v in resp.items() if k != "ResponseMetadata"}, default=str, indent=2))
    print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
