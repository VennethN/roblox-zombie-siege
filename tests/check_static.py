#!/usr/bin/env python3
"""Offline cross-reference checks for the game code (no Roblox needed).

    python3 tests/check_static.py

Checks that every remote the code uses is declared in src/shared/Remotes.luau, every sound cue the code
plays exists in the audio regions (or, before the audio is built, in docs/AUDIO.md), and every animation
name the code or configs refer to exists in Generated/AnimationData.luau, the uploaded ids or the
contract in docs/ASSETS.md, or has a stand-in in src/shared/AnimFallbacks.luau that does (the hero clips
play existing ones until they are uploaded). Prints the problems and exits 1 if there are any.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"


def luau_files() -> list[Path]:
    return [p for p in SRC.rglob("*.luau") if "Generated" not in p.parts]


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def declared_remotes() -> set[str]:
    text = read(SRC / "shared" / "Remotes.luau")
    names = set()
    for block in re.findall(r"local (?:RELIABLE|UNRELIABLE) = \{(.*?)\n\}", text, re.S):
        names.update(re.findall(r'"([A-Za-z]+)"', block))
    return names


def used_remotes() -> dict[str, set[str]]:
    used: dict[str, set[str]] = {}
    for path in luau_files():
        for name in re.findall(r'Remotes\.get\("([A-Za-z]+)"\)', read(path)):
            used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
    return used


def audio_cues() -> set[str]:
    """Cue names the built audio provides, read the way src/shared/Sounds.luau reads them: in the music and
    ambience files every region is a cue; in the sound-effect files a trailing number marks a variant.
    Before any audio is built, the cue tables in docs/AUDIO.md stand in."""
    cues: set[str] = set()
    regions = SRC / "shared" / "Generated" / "AudioRegions.luau"
    if regions.exists():
        text = read(regions)
        for file, body in re.findall(r"^\t([A-Za-z_]+) = \{\n\t\tRegions = \{(.*?)\n\t\t\}", text, re.M | re.S):
            one_per_region = file.startswith("Music") or file.startswith("Ambience")
            for region in re.findall(r"^\s*([A-Za-z0-9_]+) = \{ [\d.]+, [\d.]+ \}", body, re.M):
                stem = region if one_per_region else (re.sub(r"\d+$", "", region) or region)
                cues.add(stem)
    if not cues:
        audio_doc = ROOT / "docs" / "AUDIO.md"
        if audio_doc.exists():
            for row in read(audio_doc).splitlines():
                if row.startswith("| `"):
                    first = row.split("|")[1]
                    cues.update(re.findall(r"`([A-Za-z_0-9]+)`", first))
    return cues


def used_cues() -> dict[str, set[str]]:
    used: dict[str, set[str]] = {}
    patterns = [
        r'playSound\("([A-Za-z_]+)"',
        r'Sounds\.apply\([^,]+, "([A-Za-z_]+)"',
        r'\bSound = "([A-Za-z_]+)"',
        r'Cue = "([A-Za-z_]+)"',
        r'stinger\("([A-Za-z_]+)"\)',
        r'makeLoop\("([A-Za-z_]+)"',
        r'(?:Evac_Engine|Evac_Rotor)',
    ]
    for path in luau_files():
        text = read(path)
        for pattern in patterns[:-1]:
            for name in re.findall(pattern, text):
                used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
        # Cue names in the audio controller's tables and in the enemies' sounds({...}) tables.
        if path.name == "AudioController.luau":
            for name in re.findall(r'"(Amb_[A-Za-z]+|Combat\d|Shambler_Groan|Runner_Shriek|Bloater_Gurgle|Brute_Roar|Stalker_Sting|Evac_Engine|Evac_Rotor)"', text):
                used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
        for block in re.findall(r"[Ss]ounds\((\{.*?\})\)", text, re.S):
            for name in re.findall(r'"([A-Za-z]+_[A-Za-z0-9_]+)"', block):
                used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
    return used


# Members that only plugins and Open Cloud may write (Roblox API dump capability "PluginOrOpenCloud").
# Open Cloud Luau execution (our real-server checks) may write them, but a live game server refuses the
# write with an error, so code that sets one passes every server check and then breaks in the live game
# (it once stopped the lobby and every campaign map from building: Terrain.Decoration).
RESTRICTED_WRITES = {
    "Decoration", "GrassLength", "LightingStyle", "PrioritizeLightingQuality", "LightAttenuationMode",
    "RenderFidelity", "CollisionFidelity", "FluidFidelity", "SmoothingAngle", "LevelOfDetail",
    "FallenPartsDestroyHeight", "FallHeightEnabled", "StreamingEnabled", "StreamingMinRadius",
    "StreamingTargetRadius", "StreamOutBehavior", "StreamingIntegrityMode", "AuthorityMode",
    "DefaultListenerLocation", "UseStrafingAnimations", "BanningEnabled", "InputSinkEnabled", "RunContext",
    "VirtualCursorMode", "InteractionMode", "LoadDefaultChat", "CreateDefaultPlayerModule",
    "CreateDefaultCommands", "CreateDefaultTextChannels", "ChatTranslationEnabled", "EnableDefaultVoice",
    "UseAudioApi", "DefaultDistanceAttenuation", "MetalnessMap", "NormalMap", "RoughnessMap",
    "CageMeshId", "ReferenceMeshId", "BindOffset", "Stiffness",
}


def restricted_writes() -> list[str]:
    found = []
    pattern = re.compile(r"\.(" + "|".join(sorted(RESTRICTED_WRITES)) + r")\s*=(?!=)")
    for path in luau_files():
        for number, line in enumerate(read(path).splitlines(), 1):
            code = line.split("--", 1)[0]
            if pattern.search(code):
                found.append(f"{path.relative_to(ROOT)}:{number}: writes a member only plugins and Open Cloud may write: {line.strip()}")
    return found


def animation_names() -> set[str]:
    names: set[str] = set()
    data = SRC / "shared" / "Generated" / "AnimationData.luau"
    if data.exists():
        names.update(re.findall(r'^\t\["([A-Za-z0-9_]+)"\] = \{', read(data), re.M))
    ids = SRC / "shared" / "Generated" / "AssetIds.luau"
    if ids.exists():
        block = re.search(r"Animations = \{(.*?)\n\t\}", read(ids), re.S)
        if block:
            names.update(re.findall(r"([A-Za-z0-9_]+) = \d+", block.group(1)))
    lib = SRC / "shared" / "AnimLibrary.luau"
    if lib.exists():
        names.update(re.findall(r'(Bot_[A-Za-z]+)', read(lib)))
    contract = ROOT / "docs" / "ASSETS.md"
    if contract.exists():
        for row in read(contract).splitlines():
            m = re.match(r"\| ([A-Z][A-Za-z0-9]+_[A-Za-z0-9_]+) \| [\d.]+ \|", row)
            if m:
                names.add(m.group(1))
    # A name with a stand-in clip counts once the stand-in exists.
    for name, target in animation_fallbacks():
        if target in names:
            names.add(name)
    return names


def animation_fallbacks() -> list[tuple[str, str]]:
    """(name, stand-in) pairs from src/shared/AnimFallbacks.luau."""
    path = SRC / "shared" / "AnimFallbacks.luau"
    if not path.exists():
        return []
    return re.findall(r'^\t([A-Za-z0-9_]+) = "([A-Za-z0-9_]+)",', read(path), re.M)


def used_animations() -> dict[str, set[str]]:
    used: dict[str, set[str]] = {}
    patterns = [
        r'\bAnim = "([A-Za-z0-9_]+)"',
        r'\b(?:Hold|Ads|Fire|Reload|Sprint|Heavy) = "([A-Za-z0-9_]+)"',
        r'playAnim\([^,]+, "([A-Za-z0-9_]+)"',
        r'PlayAnim"\):FireAllClients\([^,]+, "([A-Za-z0-9_]+)"',
        r'"(?:WalkAnim|IdleAnim)", "([A-Za-z0-9_]+)"',
        r'AnimState", "([A-Za-z0-9_]+)"',
    ]
    for path in luau_files():
        text = read(path)
        for pattern in patterns:
            for name in re.findall(pattern, text):
                if "_" in name:
                    used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
        for block in re.findall(r"anims\((\{.*?\})\)", text, re.S):
            for name in re.findall(r'"([A-Za-z0-9]+_[A-Za-z0-9_]+)"', block):
                used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
        for block in re.findall(r"Light = \{ ([^}]*) \}", text):
            for name in re.findall(r'"([A-Za-z0-9]+_[A-Za-z0-9_]+)"', block):
                used.setdefault(name, set()).add(str(path.relative_to(ROOT)))
    return used


def main() -> int:
    problems: list[str] = []
    remotes = declared_remotes()
    for name, where in sorted(used_remotes().items()):
        if name not in remotes:
            problems.append(f"remote {name!r} is used but not declared ({', '.join(sorted(where))})")
    problems.extend(restricted_writes())
    cues = audio_cues()
    for name, where in sorted(used_cues().items()):
        if name not in cues:
            problems.append(f"sound cue {name!r} has no audio ({', '.join(sorted(where))})")
    animations = animation_names()
    for name, where in sorted(used_animations().items()):
        if name not in animations:
            problems.append(f"animation {name!r} doesn't exist ({', '.join(sorted(where))})")
    for name, target in animation_fallbacks():
        if target not in animations:
            problems.append(f"animation {name!r} falls back to {target!r}, which doesn't exist (src/shared/AnimFallbacks.luau)")
    for line in problems:
        print(line)
    print(f"{len(problems)} problem(s): {len(remotes)} remotes, {len(cues)} cues, {len(animations)} animations known")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
