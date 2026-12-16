#!/usr/bin/env python3
"""Build the lobby and match places with Rojo and publish them to Roblox with Open Cloud.

    ROBLOX_API_KEY=... python3 tools/publish_places.py --lobby-place-id 111 --match-place-id 222
    ROBLOX_API_KEY=... python3 tools/publish_places.py --lobby-place-id 111 --match-place-id 222 --version-type Published

Both places must already exist in the same experience (create the second place in Studio's Asset
Manager or on the Creator Dashboard; make the lobby the starting place). The script:

1. writes the two place ids into src/shared/Config/Places.luau, so each place knows where to teleport;
2. builds build/places/lobby.rbxl and build/places/match.rbxl with Rojo;
3. uploads each file as a new version of its place (Assets API, "Update Asset"), saved by default or
   published with --version-type Published, and waits for Roblox to finish processing it.

The API key must be created under your user account (group keys can't publish) and needs, for the
experience: universe-places write (saving) and universe publish (publishing).
--dry-run writes the ids and builds the places but uploads nothing.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLACES_CONFIG = ROOT / "src" / "shared" / "Config" / "Places.luau"
BUILD_DIR = ROOT / "build" / "places"
API = "https://apis.roblox.com"
PROJECTS = {"lobby": "lobby.project.json", "match": "match.project.json"}
MAX_ID = 2**53


class ApiError(RuntimeError):
    pass


def place_id(value: str) -> int:
    """argparse type: a positive integer id."""
    if not re.fullmatch(r"[0-9]{1,16}", value or ""):
        raise argparse.ArgumentTypeError(f"not a place id: {value!r}")
    number = int(value)
    if not 0 < number < MAX_ID:
        raise argparse.ArgumentTypeError(f"not a place id: {value!r}")
    return number


def api_key() -> str:
    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not key:
        raise SystemExit("ROBLOX_API_KEY is not set")
    return key


def write_places_config(lobby_id: int, match_id: int) -> None:
    text = (
        "-- Place ids of the two places in the experience. tools/publish_places.py fills these in when it\n"
        "-- publishes; set them by hand if you publish from Studio. 0 means \"not set\": teleports are skipped\n"
        "-- and each place runs on its own (handy in Studio, where teleports don't work anyway).\n"
        "return {\n"
        f"\tLobbyPlaceId = {int(lobby_id)},\n"
        f"\tMatchPlaceId = {int(match_id)},\n"
        "}\n"
    )
    PLACES_CONFIG.write_text(text)


def place_file(which: str) -> Path:
    """Output path for a place build, chosen from a fixed list so it can't point elsewhere."""
    if which not in PROJECTS:
        raise ValueError(f"unknown place {which!r}")
    return BUILD_DIR / f"{which}.rbxl"


def build(which: str) -> Path:
    output = place_file(which)
    output.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["rojo", "build", PROJECTS[which], "--output", str(output)], cwd=ROOT, check=True)
    return output


def request(method: str, url: str, *, body: bytes | None = None, headers: dict[str, str] | None = None) -> dict:
    all_headers = {"x-api-key": api_key(), "Accept": "application/json"}
    all_headers.update(headers or {})
    delay = 2.0
    for attempt in range(6):
        req = urllib.request.Request(url, data=body, method=method, headers=all_headers)
        try:
            with urllib.request.urlopen(req, timeout=300) as response:
                text = response.read().decode("utf-8")
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", "replace")[:500]
            if error.code in (429, 500, 502, 503, 504) and attempt < 5:
                time.sleep(delay)
                delay *= 2
                continue
            raise ApiError(f"{method} {url} -> HTTP {error.code}: {detail}") from None
        except urllib.error.URLError as error:
            if attempt < 5:
                time.sleep(delay)
                delay *= 2
                continue
            raise ApiError(f"{method} {url} failed: {error.reason}") from None
    raise ApiError(f"{method} {url} failed after retries")


def publish(which: str, target_place_id: int, published: bool) -> str:
    """Uploads the built place as a new version of `target_place_id`; returns the version number."""
    path = place_file(which)
    content = path.read_bytes()
    boundary = uuid.uuid4().hex
    meta = json.dumps({"assetId": int(target_place_id), "assetType": "Place", "published": bool(published)})
    body = b"".join(
        [
            f'--{boundary}\r\nContent-Disposition: form-data; name="request"\r\n\r\n{meta}\r\n'.encode(),
            f'--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="{which}.rbxl"\r\n'
            "Content-Type: application/octet-stream\r\n\r\n".encode(),
            content,
            f"\r\n--{boundary}--\r\n".encode(),
        ]
    )
    operation = request(
        "PATCH",
        f"{API}/assets/v1/assets/{int(target_place_id)}",
        body=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    for _ in range(150):
        if operation.get("done"):
            if "error" in operation:
                raise ApiError(f"Publishing {which} failed: {operation['error']}")
            response = operation.get("response", {})
            return str(response.get("revisionId", "?"))
        match = re.fullmatch(r"operations/([A-Za-z0-9\-]+)", operation.get("path") or "")
        if not match:
            raise ApiError(f"Unexpected response while publishing {which}: {operation}")
        time.sleep(2)
        operation = request("GET", f"{API}/assets/v1/operations/{match.group(1)}")
    raise ApiError(f"Timed out waiting for {which} to publish")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--lobby-place-id", type=place_id, required=True, help="place id of the lobby (the starting place)")
    parser.add_argument("--match-place-id", type=place_id, required=True, help="place id of the match place")
    parser.add_argument("--version-type", choices=["Saved", "Published"], default="Saved", help="save a version (default) or publish it live")
    parser.add_argument("--dry-run", action="store_true", help="write the ids and build, but upload nothing")
    args = parser.parse_args()
    if args.lobby_place_id == args.match_place_id:
        parser.error("the lobby and the match must be different places")

    write_places_config(args.lobby_place_id, args.match_place_id)
    print(f"Wrote {PLACES_CONFIG.relative_to(ROOT)}")
    for which in PROJECTS:
        print(f"Built {build(which).relative_to(ROOT)}")
    if args.dry_run:
        print("Dry run: nothing uploaded.")
        return 0

    published = args.version_type == "Published"
    failures = 0
    for which, target in (("lobby", args.lobby_place_id), ("match", args.match_place_id)):
        try:
            version = publish(which, target, published)
        except (ApiError, OSError) as error:
            failures += 1
            print(f"FAILED {which} (place {target}): {error}", file=sys.stderr)
            continue
        print(f"{'Published' if published else 'Saved'} {which} as version {version} of place {target}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
