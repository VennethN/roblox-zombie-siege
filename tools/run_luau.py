#!/usr/bin/env python3
"""Run a Luau script on a Roblox server of a place with Open Cloud Luau Execution, and print the result.

    ROBLOX_API_KEY=... python3 tools/run_luau.py --universe-id 123 --place-id 456 script.luau

The script runs in a fresh server of the place's latest version, with the full engine API. Its return
values and its log output are printed. Nothing it changes is kept unless it saves with
AssetService:SavePlaceAsync. The API key needs universe.place.luau-execution-session write.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

API = "https://apis.roblox.com/cloud/v2"


def api_key() -> str:
    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not key:
        raise SystemExit("ROBLOX_API_KEY is not set")
    return key


def call(method: str, url: str, body: dict | None = None) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    headers = {"x-api-key": api_key(), "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    delay = 5.0
    for attempt in range(5):
        req = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=60) as response:
                text = response.read().decode()
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", "replace")[:800]
            if error.code in (429, 500, 502, 503) and attempt < 4:
                time.sleep(delay)
                delay *= 2
                continue
            raise SystemExit(f"{method} {url} -> HTTP {error.code}: {detail}")
    raise SystemExit(f"{method} {url} failed after retries")


def run(universe_id: int, place_id: int, script: str, timeout_seconds: int) -> dict:
    """Creates a task for the place (ids are checked numbers) and waits for it to finish."""
    base = f"{API}/universes/{int(universe_id)}/places/{int(place_id)}/luau-execution-session-tasks"
    task = call("POST", base, {"script": script, "timeout": f"{int(timeout_seconds)}s"})
    path = task.get("path", "")
    if not re.fullmatch(r"universes/\d+/places/\d+/versions/\d+/luau-execution-sessions/[\w-]+/tasks/[\w-]+", path):
        raise SystemExit(f"Unexpected task: {task}")
    deadline = time.time() + timeout_seconds + 120
    while time.time() < deadline:
        time.sleep(3)
        task = call("GET", f"{API}/{path}")
        if task.get("state") in ("COMPLETE", "FAILED", "CANCELLED"):
            break
    logs = call("GET", f"{API}/{path}/logs")
    task["logs"] = logs
    return task


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--universe-id", type=int, required=True)
    parser.add_argument("--place-id", type=int, required=True)
    parser.add_argument("--timeout", type=int, default=120, help="seconds, at most 300")
    parser.add_argument("script", help="path to a .luau file")
    args = parser.parse_args()
    with open(args.script, encoding="utf-8") as handle:
        script = handle.read()
    task = run(args.universe_id, args.place_id, script, min(300, max(1, args.timeout)))
    print("state:", task.get("state"))
    if task.get("error"):
        print("error:", json.dumps(task["error"], indent=1))
    if task.get("output"):
        print("output:", json.dumps(task["output"], indent=1))
    for page in task.get("logs", {}).get("luauExecutionSessionTaskLogs", []):
        for line in page.get("messages", []):
            print("log:", line)
    return 0 if task.get("state") == "COMPLETE" else 1


if __name__ == "__main__":
    sys.exit(main())
