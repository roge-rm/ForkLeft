#!/usr/bin/env bash
# Export the single-threaded web build to build/web or the given directory.
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_dir="$project_dir/build"
out="$(realpath -m "${1:-$build_dir/web}")"
godot_bin="${FORKLEFT_GODOT:-$(command -v godot || command -v godot4 || true)}"
if [[ -z "$godot_bin" ]]; then
	godot_bin="$project_dir/../SnapRacers/tools/godot/Godot_v4.7.2-stable_linux.x86_64"
fi
if [[ ! -x "$godot_bin" ]]; then
	echo "Install Godot or point FORKLEFT_GODOT at the editor." >&2
	exit 1
fi
godot_bin="$(realpath "$godot_bin")"
version="$("$godot_bin" --version | sed 's/\.[^.]*\.[^.]*$//')"
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}"
templates="${FORKLEFT_GODOT_TEMPLATES:-$data_dir/godot/export_templates}"
portable_templates="$(dirname "$godot_bin")/editor_data/export_templates"
if [[ -z "${FORKLEFT_GODOT_TEMPLATES:-}" && ! -r "$templates/$version/web_nothreads_release.zip" ]]; then
	templates="$portable_templates"
fi
if [[ ! -r "$templates/$version/web_nothreads_release.zip" ]]; then
	echo "Install the $version web export template or set FORKLEFT_GODOT_TEMPLATES." >&2
	exit 1
fi

editor="$build_dir/web-editor"
mkdir -p "$editor/editor_data" "$out"
touch "$build_dir/.gdignore" "$editor/._sc_"
if [[ ! "$godot_bin" -ef "$editor/godot" ]]; then
	cp --reflink=auto "$godot_bin" "$editor/godot"
fi
ln -sfnT "$(realpath "$templates")" "$editor/editor_data/export_templates"
editor_version="$(cut -d. -f1-2 <<< "$version")"
cat > "$editor/editor_data/editor_settings-$editor_version.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/shutdown_adb_on_exit = false
EOF
stage="$(mktemp -d "$out/.forkleft-web.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
export ANDROID_ADB_SERVER_PORT="${FORKLEFT_ADB_SERVER_PORT:-5059}"
export XDG_DATA_HOME="$build_dir/web-userdata"
command=("$editor/godot" --headless --path "$project_dir" --export-release Web "$stage/index.html")
if command -v heavy >/dev/null; then
	heavy build "${command[@]}"
else
	"${command[@]}"
fi

for asset in index.html index.js index.wasm index.pck index.manifest.json index.service.worker.js; do
	if [[ ! -s "$stage/$asset" ]]; then
		echo "Web export is missing $asset." >&2
		exit 1
	fi
done
mv -- "$stage"/* "$out/"
echo "Web build saved to $out."
