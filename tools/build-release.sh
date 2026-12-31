#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
version=$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' project.godot)

if [[ ${1:-} == --help ]]; then
	echo "Usage: tools/build-release.sh [output-directory]"
	echo "Build the signed APK, web folder, Linux and Windows packages, and SHA256SUMS."
	exit
fi
if [[ $# -gt 1 || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
	echo "Pass at most one output directory and set a release version in project.godot." >&2
	exit 1
fi

mapfile -t android_versions < <(awk -F'"' '
	/^\[preset/ { version = "" }
	/^version\/name=/ { version = $2 }
	/^package\/unique_name="com[.]rm[.]forkleft"$/ { print version }
' export_presets.cfg)
if [[ ${#android_versions[@]} != 2 ]]; then
	echo "Expected the Android and Android emulator production presets." >&2
	exit 1
fi
for android_version in "${android_versions[@]}"; do
	if [[ "$android_version" != "$version" ]]; then
		echo "Android preset version $android_version differs from project version $version." >&2
		exit 1
	fi
done

out=$(realpath -m "${1:-build/release-$version}")
if [[ -e "$out" || -L "$out" ]]; then
	echo "Output directory already exists: $out" >&2
	exit 1
fi
mkdir -p "$(dirname "$out")"
stage=$(mktemp -d "$(dirname "$out")/.forkleft-$version.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT

tools/build-android.sh --release "$stage/ForkLeft-$version.apk"
rm -f -- "$stage/ForkLeft-$version.apk.idsig"
tools/build-web.sh "$stage/web"
heavy build tools/package-desktop.sh "$stage"

(
	cd "$stage"
	artifacts=(
		"ForkLeft-$version.apk"
		"forkleft_${version}_amd64.deb"
		"forkleft_${version}_arm64.deb"
		"forkleft-$version-x86_64.AppImage"
		"forkleft-$version-aarch64.AppImage"
		"forkleft-$version-windows-x64.zip"
		"forkleft-$version-setup.exe"
	)
	test -s web/index.html
	sha256sum "${artifacts[@]}" > SHA256SUMS
	find web -type f -print0 | sort -z | xargs -0 -r sha256sum > SHA256SUMS.web
)
mv -T -- "$stage" "$out"
trap - EXIT
printf 'ForkLeft %s release files in %s\n' "$version" "$out"
