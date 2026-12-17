#!/usr/bin/env python3
"""Upload the Blender exports to Roblox with Open Cloud and write the asset ids into the game.

    ROBLOX_API_KEY=... python3 tools/upload_assets.py --reviewed

* Models:     assets/models/<Name>.fbx               -> asset type Model
* Animations: assets/animations/build/<Name>.rbxm    -> asset type Animation
* UI images:  assets/ui/<Name>.png                   -> asset type Image
* Audio:      assets/audio/<Name>.ogg                -> asset type Audio (sprites; regions in regions.json)

Look at the renders in assets/previews/ before uploading; --reviewed confirms you did. Uploaded ids
and file hashes are kept in assets/manifest.json, so a re-run only uploads files that changed (a
changed model is uploaded as a new version of the same asset; a changed image, animation or sound
becomes a new asset, and the id it replaces stays in the manifest under "previous_ids"). Ids are kept
per creator, so switching between --group-id and your user does not lose the other set. The ids end
up in src/shared/Generated/AssetIds.luau.

Part colours and materials are not uploaded: blender/scripts/export_assets.py writes them to
src/shared/Generated/ModelStyles.luau next to the ids.

The API key needs the "asset" read and write permissions. By default assets belong to the user who
owns the key; pass --group-id to upload to a group instead. The experience that uses the assets must
belong to the same user or group, or Roblox will not let it load them.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODELS_DIR = ROOT / "assets" / "models"
ANIMATIONS_DIR = ROOT / "assets" / "animations" / "build"
IMAGES_DIR = ROOT / "assets" / "ui"
AUDIO_DIR = ROOT / "assets" / "audio"
MANIFEST_PATH = ROOT / "assets" / "manifest.json"
ASSET_IDS_PATH = ROOT / "src" / "shared" / "Generated" / "AssetIds.luau"

API = "https://apis.roblox.com"
NAME_PATTERN = re.compile(r"^[A-Za-z][A-Za-z0-9_]{0,48}$")

KINDS = {
    "Model": {"dir": MODELS_DIR, "suffix": ".fbx", "content_type": "model/fbx"},
    "Animation": {"dir": ANIMATIONS_DIR, "suffix": ".rbxm", "content_type": "model/x-rbxm"},
    "Image": {"dir": IMAGES_DIR, "suffix": ".png", "content_type": "image/png"},
    "Audio": {"dir": AUDIO_DIR, "suffix": ".ogg", "content_type": "audio/ogg"},
}


class ApiError(RuntimeError):
    pass


def api_key() -> str:
    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not key:
        raise SystemExit("ROBLOX_API_KEY is not set")
    return key


def request(method: str, url: str, *, body: bytes | None = None, headers: dict[str, str] | None = None) -> dict:
    """Sends one request with the API key, retrying rate limits and server errors."""
    all_headers = {"x-api-key": api_key(), "Accept": "application/json"}
    all_headers.update(headers or {})
    delay = 2.0
    for attempt in range(6):
        req = urllib.request.Request(url, data=body, method=method, headers=all_headers)
        try:
            with urllib.request.urlopen(req, timeout=120) as response:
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


def key_owner() -> int:
    data = json.dumps({"apiKey": api_key()}).encode()
    req = urllib.request.Request(
        f"{API}/api-keys/v1/introspect", data=data, method="POST", headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=30) as response:
        info = json.loads(response.read())
    return int(info["authorizedUserId"])


def multipart(fields: dict[str, str], file_name: str, file_bytes: bytes, content_type: str) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
        )
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="{file_name}"\r\n'
        f"Content-Type: {content_type}\r\n\r\n".encode()
    )
    parts.append(file_bytes)
    parts.append(f"\r\n--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def wait_for_operation(operation: dict) -> dict:
    path = operation.get("path") or ""
    match = re.fullmatch(r"operations/([A-Za-z0-9\-]+)", path)
    if operation.get("done"):
        return operation.get("response", {})
    if not match:
        raise ApiError(f"Unexpected operation: {operation}")
    operation_id = match.group(1)
    for _ in range(90):
        time.sleep(2)
        status = request("GET", f"{API}/assets/v1/operations/{operation_id}")
        if status.get("done"):
            if "error" in status:
                raise ApiError(f"Upload failed: {status['error']}")
            return status.get("response", {})
    raise ApiError(f"Timed out waiting for operation {operation_id}")


def asset_file(kind: str, name: str) -> Path:
    """Path of an export, built from a checked name so it can't leave the export folder."""
    if kind not in KINDS or not NAME_PATTERN.fullmatch(name):
        raise ValueError(f"Bad asset {kind}/{name}")
    spec = KINDS[kind]
    path = (spec["dir"] / f"{name}{spec['suffix']}").resolve()
    if path.parent != spec["dir"].resolve():
        raise ValueError(f"Bad asset path for {name}")
    return path


def creator(user_id: int | None, group_id: int | None) -> dict:
    if group_id:
        return {"groupId": str(group_id)}
    return {"userId": str(user_id)}


def upload(kind: str, name: str, owner: dict, existing_id: int | None) -> int:
    path = asset_file(kind, name)
    content = path.read_bytes()
    spec = KINDS[kind]
    meta = {
        "assetType": kind,
        "displayName": f"ZombieSiege_{name}"[:50],
        "description": f"Zombie Siege game asset: {name} (made in Blender)",
        "creationContext": {"creator": owner},
    }
    # Only model (FBX) content can be updated in place; everything else gets a new asset. If the update is
    # refused, the model is uploaded as a new asset instead (the old id is kept in the manifest's history).
    if existing_id and kind == "Model":
        meta["assetId"] = str(existing_id)
        body, content_type = multipart({"request": json.dumps(meta)}, path.name, content, spec["content_type"])
        try:
            operation = request("PATCH", f"{API}/assets/v1/assets/{existing_id}", body=body,
                                headers={"Content-Type": content_type})
            wait_for_operation(operation)
            return existing_id
        except ApiError as error:
            print(f"note: updating Model {name} ({existing_id}) failed, uploading it as a new asset: {error}",
                  file=sys.stderr)
            del meta["assetId"]
    body, content_type = multipart({"request": json.dumps(meta)}, path.name, content, spec["content_type"])
    operation = request("POST", f"{API}/assets/v1/assets", body=body, headers={"Content-Type": content_type})
    response = wait_for_operation(operation)
    asset_id = response.get("assetId")
    if not asset_id:
        raise ApiError(f"No asset id in response for {name}: {response}")
    return int(asset_id)


def moderation_state(asset_id: int) -> str:
    try:
        info = request("GET", f"{API}/assets/v1/assets/{int(asset_id)}?readMask=moderationResult")
    except ApiError as error:
        return f"unknown ({error})"
    return info.get("moderationResult", {}).get("moderationState", "unknown")


def load_manifest() -> dict:
    """Uploaded ids and file hashes per creator ("User:<id>" or "Group:<id>")."""
    data = json.loads(MANIFEST_PATH.read_text()) if MANIFEST_PATH.exists() else {}
    if "Creators" not in data:  # older single-creator format
        creators = {}
        if data.get("CreatorType") and data.get("CreatorId"):
            creators[f"{data['CreatorType']}:{data['CreatorId']}"] = {kind: data.get(kind, {}) for kind in KINDS}
        data = {"Creators": creators, "Active": next(iter(creators), None)}
    return data


def save_manifest(manifest: dict) -> None:
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")


def write_asset_ids(manifest: dict, owner_type: str, owner_id: int) -> None:
    def table(kind: str) -> str:
        entries = manifest.get(kind, {})
        lines = [f"\t\t{name} = {int(entry['id'])}," for name, entry in sorted(entries.items())]
        return "{\n" + "\n".join(lines) + "\n\t}" if lines else "{}"

    text = (
        "-- Generated by tools/upload_assets.py after uploading the Blender exports. Do not edit by hand.\n"
        "-- Empty tables mean nothing has been uploaded yet: the game then uses part-built stand-in models and the\n"
        "-- keyframe data in Generated/AnimationData.\n"
        "return {\n"
        f'\tCreatorType = "{owner_type}",\n'
        f"\tCreatorId = {int(owner_id)},\n"
        f"\tModels = {table('Model')},\n"
        f"\tAnimations = {table('Animation')},\n"
        f"\tImages = {table('Image')},\n"
        f"\tAudio = {table('Audio')},\n"
        "}\n"
    )
    ASSET_IDS_PATH.write_text(text)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--reviewed", action="store_true", help="confirm you checked assets/previews for appropriate content")
    parser.add_argument("--group-id", type=int, help="upload to this group instead of the key's user")
    parser.add_argument("--only", nargs="*", help="upload only these names")
    parser.add_argument("--dry-run", action="store_true", help="list what would be uploaded")
    parser.add_argument("--status-all", action="store_true", help="print the moderation state of every recorded asset")
    args = parser.parse_args()

    owner_type = "Group" if args.group_id else "User"
    owner_id = args.group_id or key_owner()
    owner = creator(None if args.group_id else owner_id, args.group_id)
    manifest = load_manifest()
    owner_key = f"{owner_type}:{owner_id}"
    records = manifest["Creators"].setdefault(owner_key, {})

    pending: list[tuple[str, str, str]] = []
    for kind, spec in KINDS.items():
        for path in sorted(spec["dir"].glob(f"*{spec['suffix']}")):
            name = path.stem
            if not NAME_PATTERN.fullmatch(name) or (args.only and name not in args.only):
                continue
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            entry = records.get(kind, {}).get(name)
            if entry and entry.get("sha256") == digest:
                continue
            pending.append((kind, name, digest))

    print(f"Assets for {owner_key}")
    if not pending:
        print("Nothing to upload: every export is already uploaded for this creator")
    for kind, name, _ in pending:
        print(f"{'would upload' if args.dry_run else 'upload'}: {kind} {name}")
    if args.dry_run:
        return 0
    if pending and not args.reviewed:
        print("Check the renders in assets/previews/ first, then re-run with --reviewed.", file=sys.stderr)
        return 2

    failures = 0
    uploaded: list[tuple[str, str, int]] = []
    for kind, name, digest in pending:
        previous = records.get(kind, {}).get(name)
        existing = previous.get("id") if previous else None
        try:
            asset_id = upload(kind, name, owner, existing)
        except (ApiError, OSError, ValueError) as error:
            failures += 1
            print(f"FAILED {kind} {name}: {error}", file=sys.stderr)
            continue
        entry = {"id": asset_id, "sha256": digest}
        if previous:
            history = list(previous.get("previous_ids", []))
            if previous.get("id") and int(previous["id"]) != asset_id:
                history.append(int(previous["id"]))
            if history:
                entry["previous_ids"] = history
        records.setdefault(kind, {})[name] = entry
        save_manifest(manifest)
        uploaded.append((kind, name, asset_id))
        print(f"ok {kind} {name} -> {asset_id}")
        time.sleep(0.5)

    # The game uses this creator's assets from now on.
    manifest["Active"] = owner_key
    save_manifest(manifest)
    write_asset_ids(records, owner_type, owner_id)
    if args.status_all:
        listing = [(kind, name, entry["id"]) for kind in KINDS for name, entry in sorted(records.get(kind, {}).items())]
    else:
        listing = uploaded
    print("\nModeration status%s:" % ("" if args.status_all else " of this run's uploads (--status-all lists every asset)"))
    for kind, name, asset_id in listing:
        print(f"  {kind:9} {name:24} {asset_id:>14}  {moderation_state(asset_id)}")
    print(f"\nWrote {ASSET_IDS_PATH.relative_to(ROOT)}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
