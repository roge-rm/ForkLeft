#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_bin="${FORKLEFT_GODOT:-$project_dir/../SnapRacers/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
templates="${FORKLEFT_GODOT_TEMPLATES:-$(dirname "$godot_bin")/editor_data/export_templates}"
build_dir="$project_dir/build"
preset=Android
default_apk=build/forkleft-debug.apk
if [[ "${1:-}" == --emulator ]]; then
	preset="Android emulator"
	default_apk="$build_dir/forkleft-emulator.apk"
	shift
fi
apk_path="$(realpath -m "${1:-$default_apk}")"
android_sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Android/Sdk}}"
java_sdk="${JAVA_HOME:-/usr/lib/jvm/default-java}"

godot_bin="$(realpath "$godot_bin")"
templates="$(realpath "$templates")"
editor="$build_dir/godot"

# Keep Godot's export scratch files out of the sibling project's editor data.
mkdir -p "$editor/editor_data" "$(dirname "$apk_path")"
touch "$build_dir/.gdignore" "$editor/._sc_"
cp --update --reflink=auto "$godot_bin" "$editor/godot"
ln -sfnT "$templates" "$editor/editor_data/export_templates"
cat > "$editor/editor_data/editor_settings-4.7.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$android_sdk"
export/android/java_sdk_path = "$java_sdk"
export/android/shutdown_adb_on_exit = false
EOF
export ANDROID_ADB_SERVER_PORT="${FORKLEFT_ADB_SERVER_PORT:-5059}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$build_dir/userdata}"
heavy build "$editor/godot" --headless --path "$project_dir" --export-debug "$preset" "$apk_path"
