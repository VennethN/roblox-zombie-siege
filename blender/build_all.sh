#!/usr/bin/env bash
# Rebuild every Blender-made asset for Zombie Siege, headless.
#
#   blender/build_all.sh            # build .blend, export, build .rbxm, render previews
#   SKIP_RENDER=1 blender/build_all.sh
#   FROM_BLEND=1 blender/build_all.sh   # keep blender/build/zombie_siege_assets.blend
#                                       # (hand edits made in Blender) and only export
#
# Needs: blender (4.2+), rojo (7.x). Optional: luau-lsp (parse check).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
BLENDER="${BLENDER:-blender}"
ROJO="${ROJO:-rojo}"
BLEND="$HERE/build/zombie_siege_assets.blend"

cd "$REPO"

if [[ "${FROM_BLEND:-0}" != "1" ]]; then
  echo "== 1/6 build scene (props, rig, actions)"
  "$BLENDER" -b --factory-startup -P "$HERE/scripts/build_scene.py" 2>&1 | grep -E 'BUILD_OK|Error|Traceback|assert' || true
  [[ -f "$BLEND" ]] || { echo "build failed: $BLEND missing"; exit 1; }
fi

echo "== 2/6 export FBX, KeyframeSequence .rbxmx and AnimationData.luau"
"$BLENDER" -b "$BLEND" -P "$HERE/scripts/export_assets.py" 2>&1 | grep -E 'EXPORT_OK|ROUND_TRIP|Error|Traceback' || true

echo "== 3/6 build binary .rbxm animations with Rojo"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p assets/animations/build
count=0
for f in assets/animations/*.rbxmx; do
  name="$(basename "$f" .rbxmx)"
  printf '{ "name": "%s", "tree": { "$path": "%s" } }\n' "$name" "$REPO/$f" > "$TMP/$name.project.json"
  "$ROJO" build "$TMP/$name.project.json" -o "assets/animations/build/$name.rbxm" > "$TMP/$name.log" 2>&1 \
    || { cat "$TMP/$name.log"; echo "rojo build failed for $name"; exit 1; }
  count=$((count + 1))
done
echo "built $count .rbxm files"

echo "== 4/6 parse-check AnimationData.luau"
if command -v luau-lsp > /dev/null; then
  luau-lsp analyze --platform=standard src/shared/Generated/AnimationData.luau && echo "AnimationData.luau OK"
else
  echo "luau-lsp not found, skipped"
fi

if [[ "${SKIP_RENDER:-0}" != "1" ]]; then
  echo "== 5/6 render previews (Cycles, CPU)"
  "$BLENDER" -b "$BLEND" -P "$HERE/scripts/render_previews.py" 2>&1 | grep -E 'RENDER_OK|Error|Traceback' || true
  python3 "$HERE/scripts/compose_sheets.py"
  echo "== 6/6 render UI portraits and icons"
  "$BLENDER" -b "$BLEND" -P "$HERE/scripts/render_ui.py" 2>&1 | grep -E 'UI_OK|Error|Traceback' || true
  python3 "$HERE/scripts/ui_post.py"
fi
echo "done"
