#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d "${TMPDIR:-/tmp}/YinyueVoice.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
version=$(plutil -extract CFBundleShortVersionString raw macos/Info.plist)
app="$stage/银月播报.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res/yinyue_assets" "$stage/Yinyue.iconset" .build dist
sw=(swiftc -swift-version 6 -target arm64-apple-macosx14.0 -module-cache-path .build/ModuleCache)
"${sw[@]}" macos/Icon.swift -o "$stage/make-icon"
"$stage/make-icon" "$stage/Yinyue.iconset"
iconutil -c icns "$stage/Yinyue.iconset" -o "$res/Yinyue.icns"
cp -X macos/Info.plist "$app/Contents/"
# Allowlist resources. Never recursively copy a project, home folder or runtime.
cp -X macos/bootstrap.sh yinyue.py pyproject.toml uv.lock README.md LICENSE "$res/"
cp -X yinyue_assets/{__init__.py,reference.wav,transcript.txt} "$res/yinyue_assets/"
printf '%s\n' "$version" > "$res/version.txt"
"${sw[@]}" -O macos/Sources/*.swift -o "$app/Contents/MacOS/YinyueVoice"
codesign --force --sign - --identifier com.zcluster.YinyueVoice "$app"
codesign --verify --strict --verbose=2 "$app"
zip="dist/Yinyue-Voice-$version-macOS-arm64.zip"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$app" "$stage/App.zip"
mv "$stage/App.zip" "$zip"
shasum -a 256 "$zip"
