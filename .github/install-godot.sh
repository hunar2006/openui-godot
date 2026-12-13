#!/usr/bin/env bash
set -euo pipefail

version=$1
cd "$RUNNER_TEMP"
base="https://github.com/godotengine/godot-builds/releases/download/$version-stable"
editor="Godot_v$version-stable_linux.x86_64"
curl -fsSL --retry 3 "$base/SHA512-SUMS.txt" -o checksums
download() {
  curl -fsSL --retry 3 "$base/$1" -o "$1"
  awk -v file="$1" '$2 == file' checksums | sha512sum --check
}

download "$editor.zip"
unzip -q "$editor.zip"
mv "$editor" godot
echo "$RUNNER_TEMP" >> "$GITHUB_PATH"

if [[ ${2:-} == web ]]; then
  target="$HOME/.local/share/godot/export_templates/$version.stable"
  if [[ ! -f "$target/web_nothreads_release.zip" ]]; then
    templates="Godot_v$version-stable_export_templates.tpz"
    download "$templates"
    mkdir -p "$target"
    unzip -qj "$templates" 'templates/web*nothreads*release.zip' -d "$target"
  fi
fi
