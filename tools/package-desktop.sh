#!/usr/bin/env bash
# Build the Linux packages and Windows installer and ZIP for the version in project.godot.
# Run with: heavy build tools/package-desktop.sh [output-directory]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
out="$(realpath -m "${1:-build/desktop/release}")"
version="$(sed -n 's/^config\/version="\([0-9][0-9.]*\)"$/\1/p' project.godot)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || [[ $# -gt 1 ]]; then
	echo "Expected a three-part project version and at most one output directory." >&2
	exit 1
fi

# Use the release editor and its matching templates without writing to its settings.
reference="${FORKLEFT_SNAPRACERS:-$root/../SnapRacers}"
godot_bin="${FORKLEFT_GODOT:-$reference/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
templates="${FORKLEFT_GODOT_TEMPLATES:-$(dirname "$godot_bin")/editor_data/export_templates}"
if [[ ! -x "$godot_bin" || ! -d "$templates" ]]; then
	echo "Set FORKLEFT_GODOT and FORKLEFT_GODOT_TEMPLATES to the release editor and its template directory." >&2
	exit 1
fi
godot_bin="$(realpath "$godot_bin")"
templates="$(realpath "$templates")"
for tool in convert curl docker dpkg-deb python3 readelf sha256sum; do
	if ! command -v "$tool" >/dev/null; then
		echo "Install $tool to build the desktop packages." >&2
		exit 1
	fi
done

nsis_image="${FORKLEFT_NSIS_IMAGE:-apogee-windows}"
if ! docker image inspect "$nsis_image" >/dev/null; then
	echo "The Docker image $nsis_image with NSIS is needed to build the Windows installer." >&2
	exit 1
fi

src="$root/tools/desktop"
build="$root/build/desktop"
downloads="$root/build/downloads"
reference_downloads="$reference/build/downloads"
mkdir -p "$build" "$downloads" "$out"
touch "$root/build/.gdignore"
stage="$(mktemp -d "$build/package.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage"/{editor/editor_data,linux-x86_64,linux-arm64,windows-x86_64,packages,tmp}
cp --reflink=auto "$godot_bin" "$stage/editor/godot"
touch "$stage/editor/._sc_"
ln -s "$templates" "$stage/editor/editor_data/export_templates"
cat > "$stage/editor/editor_data/editor_settings-4.7.tres" <<'SETTINGS'
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/shutdown_adb_on_exit = false
SETTINGS
export ANDROID_ADB_SERVER_PORT="${FORKLEFT_ADB_SERVER_PORT:-5059}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$root/build/userdata}"
export TMPDIR="$stage/tmp"

run_editor() {
	local log="$1"
	shift
	if ! "$stage/editor/godot" --headless --path "$root" "$@" > "$build/$log" 2>&1; then
		tail -40 "$build/$log" >&2
		return 1
	fi
}
run_editor import.log --import
run_editor linux-x86_64.log --export-release "Linux x86_64" "$stage/linux-x86_64/forkleft"
run_editor linux-arm64.log --export-release "Linux arm64" "$stage/linux-arm64/forkleft"
run_editor windows-x86_64.log --export-release "Windows x86_64" "$stage/windows-x86_64/ForkLeft.exe"

LC_ALL=C readelf -h "$stage/linux-x86_64/forkleft" | grep -F "Advanced Micro Devices X86-64" >/dev/null
LC_ALL=C readelf -h "$stage/linux-arm64/forkleft" | grep -F "AArch64" >/dev/null
if [[ ! -s "$stage/windows-x86_64/ForkLeft.exe" ]]; then
	echo "Windows export did not produce ForkLeft.exe." >&2
	exit 1
fi

# Reuse the pinned tools from the SnapRacers build cache when there is one.
fetch() {
	local url="$1" digest="$2" file cached
	file="$downloads/${url##*/}"
	cached="$reference_downloads/${url##*/}"
	if [[ -f "$cached" ]] && printf '%s  %s\n' "$digest" "$cached" | sha256sum --check --status; then
		printf '%s\n' "$cached"
		return
	fi
	if [[ ! -f "$file" ]] || ! printf '%s  %s\n' "$digest" "$file" | sha256sum --check --status; then
		curl -fsSL --output "$stage/${url##*/}" "$url"
		if ! printf '%s  %s\n' "$digest" "$stage/${url##*/}" | sha256sum --check --status; then
			echo "$url: wrong checksum." >&2
			return 1
		fi
		mv "$stage/${url##*/}" "$file"
	fi
	printf '%s\n' "$file"
}
appimagetool="$(fetch https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage \
	ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0)"
runtime_x86_64="$(fetch https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 \
	2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d)"
runtime_aarch64="$(fetch https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-aarch64 \
	00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444)"
install -m 755 "$appimagetool" "$stage/appimagetool"

icon="$root/art/kit/launcher.svg"
convert -background none "$icon" -resize 256x256 "$stage/forkleft.png"
convert "$stage/forkleft.png" -define icon:auto-resize=256,128,64,48,32,16 "$stage/forkleft.ico"

make_deb() {
	local arch="$1" binary="$2"
	local dest="$stage/deb-$arch" size glibc
	install -D -m 755 "$binary" "$dest/usr/lib/forkleft/forkleft"
	install -D -m 755 "$src/launcher" "$dest/usr/games/forkleft"
	install -D -m 644 "$src/forkleft.desktop" "$dest/usr/share/applications/forkleft.desktop"
	install -D -m 644 "$stage/forkleft.png" "$dest/usr/share/icons/hicolor/256x256/apps/forkleft.png"
	install -D -m 644 "$root/LICENSE" "$dest/usr/share/doc/forkleft/copyright"
	size="$(du -sk "$dest" | cut -f1)"
	glibc="$(LC_ALL=C readelf --version-info "$binary" | sed -n 's/.*Name: GLIBC_\([0-9.]*\) .*/\1/p' | sort -V | tail -1)"
	test -n "$glibc"
	mkdir -p "$dest/DEBIAN"
	sed "s/@VERSION@/$version/; s/@ARCH@/$arch/; s/@SIZE@/$size/; s/@GLIBC@/$glibc/" \
		"$src/control" > "$dest/DEBIAN/control"
	dpkg-deb --root-owner-group -Zxz --build "$dest" "$stage/packages/forkleft_${version}_$arch.deb"
}

make_appimage() {
	local arch="$1" binary="$2" runtime="$3"
	local dest="$stage/AppDir-$arch"
	install -D -m 755 "$binary" "$dest/usr/lib/forkleft/forkleft"
	install -m 755 "$src/AppRun" "$dest/AppRun"
	install -m 644 "$src/forkleft.desktop" "$dest/forkleft.desktop"
	install -m 644 "$stage/forkleft.png" "$dest/forkleft.png"
	install -m 644 "$root/LICENSE" "$dest/LICENSE"
	ARCH="$arch" APPIMAGE_EXTRACT_AND_RUN=1 "$stage/appimagetool" --no-appstream --runtime-file "$runtime" \
		"$dest" "$stage/packages/forkleft-$version-$arch.AppImage"
}

make_deb amd64 "$stage/linux-x86_64/forkleft"
make_deb arm64 "$stage/linux-arm64/forkleft"
make_appimage x86_64 "$stage/linux-x86_64/forkleft" "$runtime_x86_64"
make_appimage aarch64 "$stage/linux-arm64/forkleft" "$runtime_aarch64"

# Use the same per-user NSIS setup as SnapRacers, with ForkLeft's icon and executable.
install -m 644 "$root/LICENSE" "$stage/LICENSE"
install -m 644 "$src/installer.nsi" "$stage/installer.nsi"
docker run --rm --user "$(id -u):$(id -g)" -v "$stage:/work" -w /work "$nsis_image" \
	makensis -V2 "-DVERSION=$version" -DEXE=/work/windows-x86_64/ForkLeft.exe \
	-DLICENSE=/work/LICENSE -DICON=/work/forkleft.ico "-DOUT=/work/packages/forkleft-$version-setup.exe" installer.nsi

python3 -I - "$stage" "$version" <<'PY'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

stage = Path(sys.argv[1])
version = sys.argv[2]
name = f"forkleft-{version}"
with ZipFile(stage / "packages" / f"{name}-windows-x64.zip", "w", ZIP_DEFLATED) as archive:
    archive.write(stage / "windows-x86_64" / "ForkLeft.exe", f"{name}/ForkLeft.exe")
    archive.write(stage / "LICENSE", f"{name}/LICENSE.txt")
PY

mv "$stage/packages/"* "$out/"
ls -lh "$out"
