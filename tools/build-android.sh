#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_bin="${FORKLEFT_GODOT:-$project_dir/../SnapRacers/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
templates="${FORKLEFT_GODOT_TEMPLATES:-$(dirname "$godot_bin")/editor_data/export_templates}"
build_dir="$project_dir/build"
preset=Android
export_mode=--export-debug
default_apk="$build_dir/forkleft-debug.apk"
if [[ "${1:-}" == --emulator ]]; then
	preset="Android emulator"
	default_apk="$build_dir/forkleft-emulator.apk"
	shift
elif [[ "${1:-}" == --release ]]; then
	set +x
	export_mode=--export-release
	default_apk="$build_dir/forkleft-release.apk"
	shift

	signing="${FORKLEFT_SIGNING_PROPERTIES:-$project_dir/../Keys/forkleft-keystore.properties}"
	if [[ ! -r "$signing" ]]; then
		echo "ForkLeft release signing properties are unavailable." >&2
		exit 1
	fi
	signing_value() { sed -n "s/^$1=//p" "$signing"; }
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(signing_value storeFile)"
	export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$(signing_value keyAlias)"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(signing_value storePassword)"
	if [[ ! -r "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" || -z "$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
		|| -z "$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" ]]; then
		echo "ForkLeft release signing properties are incomplete." >&2
		exit 1
	fi
fi
apk_path="$(realpath -m "${1:-$default_apk}")"

# The radio's songs aren't in the repo. Copy them in from FORKLEFT_MUSIC if it's there,
# otherwise the game builds without music.
music_dir="${FORKLEFT_MUSIC:-$HOME/Projects/material/forkleft/music}"
if compgen -G "$music_dir/*.ogg" > /dev/null; then
	cp --update "$music_dir"/*.ogg "$project_dir/audio/music/"
else
	echo "No music in $music_dir, building without the radio." >&2
fi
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
heavy build "$editor/godot" --headless --path "$project_dir" "$export_mode" "$preset" "$apk_path"
