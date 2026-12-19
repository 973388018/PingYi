#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
./build.sh debug
scratch="$(mktemp -d "$PWD/.build/blender-check.XXXXXX")"
export BLENDER_USER_RESOURCES="$scratch/user"
export TMPDIR="$scratch/"
mkdir -p "$BLENDER_USER_RESOURCES"
/Applications/Blender.app/Contents/MacOS/Blender --factory-startup -Y --window-maximized --python-expr "import bpy; p = bpy.context.preferences; p.use_preferences_save = False; p.view.language = 'en_US'; p.view.show_splash = False" >"$scratch/blender.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
sleep 4
.build/屏译.app/Contents/MacOS/PingYi --check-ui --blender "$pid"
