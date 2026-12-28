#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

BLENDER_BIN=""
if command -v blender >/dev/null 2>&1; then
  BLENDER_BIN="$(command -v blender)"
elif [ -x "/Applications/Blender.app/Contents/MacOS/Blender" ]; then
  BLENDER_BIN="/Applications/Blender.app/Contents/MacOS/Blender"
fi

if [ -z "$BLENDER_BIN" ]; then
  echo "[MBBL4K] Blender not found in PATH or /Applications/Blender.app."
  echo "Open Blender manually -> Scripting -> Open setup_blender_rig.py -> Run Script,"
  echo "or File -> Import -> glTF 2.0 -> mbbl4k_player14.glb"
  exit 1
fi

if [ -f "mbbl4k_player14.blend" ]; then
  exec "$BLENDER_BIN" "$(pwd)/mbbl4k_player14.blend"
else
  exec "$BLENDER_BIN" --python "$(pwd)/setup_blender_rig.py"
fi
