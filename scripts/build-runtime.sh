#!/bin/bash
# Builds ONNX Runtime from Microsoft's source into Vendor/, once. build.sh and make-app.sh run this when it is missing.
# It takes about ten minutes on an M1 Pro and needs cmake (brew install cmake) and Python 3.
#
# Why not the official library: from 1.32 it reports to Microsoft unless told not to before it starts. This build leaves that
# code out, holds only the operations Pluck's models use (runtime-ops.config), and becomes part of Pluck itself, so there is
# no separate file for anyone to swap.
set -euo pipefail
cd "$(dirname "$0")/.."
version=1.32.0
commit=fab30a46491a40f5e4c968b80e8a59acbbb91b53
library=Vendor/onnxruntime/libonnxruntime.a
macos=14.0
# Neither Microsoft's telemetry nor code that needs a newer macOS than Pluck does.
check() {
  if grep -qaE 'events\.data\.microsoft|OneCollector' "$1"; then echo "Telemetry code in $1. Delete it and build again." >&2; return 1; fi
  local newest; newest=$(otool -l "$1" | awk '$1 == "minos" { print $2 }' | sort -Vu | tail -1)
  if [ -z "$newest" ] || [ "$(printf '%s\n' "$newest" "$macos" | sort -V | tail -1)" != "$macos" ]; then
    echo "$1 was built for macOS ${newest:-unknown}, not $macos. Delete it and build again." >&2; return 1
  fi
}
if [ -f "$library" ]; then check "$library"; exit; fi
root=$PWD; work="$root/.build/runtime"
mkdir -p "$work"
[ -d "$work/source" ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "v$version" https://github.com/microsoft/onnxruntime.git "$work/source"
# A tag can be moved, a commit can't. It pins the checksums of everything the build downloads too (cmake/deps.txt).
if [ "$(git -C "$work/source" rev-parse HEAD)" != "$commit" ] || [ -n "$(git -C "$work/source" status --porcelain)" ]; then
  echo "The runtime's source is not the expected commit. Delete $work/source and try again." >&2; exit 1
fi
python3 -m venv "$work/venv" && "$work/venv/bin/pip" -q --disable-pip-version-check install --require-hashes --only-binary :all: -r scripts/runtime-requirements.txt
export PATH="$work/venv/bin:$PATH"
(cd "$work/source" && nice ./build.sh --config MinSizeRel --parallel "$(sysctl -n hw.perflevel0.physicalcpu)" --skip_tests --no_telemetry \
  --compile_no_warning_as_error --osx_arch arm64 --include_ops_by_config "$root/scripts/runtime-ops.config" \
  --cmake_extra_defines onnxruntime_BUILD_UNIT_TESTS=OFF CMAKE_POLICY_VERSION_MINIMUM=3.5 CMAKE_OSX_DEPLOYMENT_TARGET="$macos" --build_dir "$work/out") > "$work/build.log" 2>&1 \
  || { tail -20 "$work/build.log" >&2; exit 1; }
made="$work/libonnxruntime.a"
rm -f "$made"
find "$work/out/MinSizeRel" -name '*.a' | grep -vE 'gtest|gmock|test' | tr '\n' '\0' | xargs -0 libtool -static -no_warning_for_no_symbols -o "$made"
check "$made"
# Into place only once it has passed.
mkdir -p Vendor/onnxruntime
cp "$work/source/LICENSE" "$work/source/ThirdPartyNotices.txt" Vendor/onnxruntime/
mv "$made" "$library"
