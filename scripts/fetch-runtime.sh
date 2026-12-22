#!/bin/bash
# Puts ONNX Runtime into Vendor/, from Microsoft's release page. make-app.sh runs this when it is missing.
set -euo pipefail
cd "$(dirname "$0")/.."
version=1.32.0
name="onnxruntime-osx-arm64-$version"
sha256=8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043
[ -f Vendor/onnxruntime/lib/libonnxruntime.1.dylib ] && exit 0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fL --progress-bar -o "$work/runtime.tgz" "https://github.com/microsoft/onnxruntime/releases/download/v$version/$name.tgz"
echo "$sha256  $work/runtime.tgz" | shasum -a 256 -c - >/dev/null || { echo "The download does not match the expected checksum." >&2; exit 1; }
tar -xzf "$work/runtime.tgz" -C "$work"
mkdir -p Vendor/onnxruntime/lib
cp "$work/$name/LICENSE" "$work/$name/ThirdPartyNotices.txt" Vendor/onnxruntime/
cp -L "$work/$name/lib/libonnxruntime.1.dylib" Vendor/onnxruntime/lib/
ln -sf libonnxruntime.1.dylib Vendor/onnxruntime/lib/libonnxruntime.dylib
