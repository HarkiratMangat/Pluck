#!/bin/bash
# Builds the helper that runs the extra reader for handwriting (Sources/Scribe) into Vendor/, with llama.cpp from its source.
# make-app.sh runs this. The first time takes about a minute and needs cmake (brew install cmake).
#
# Only the parts that run a model are built: no server, no tools, and nothing that could go online.
set -euo pipefail
cd "$(dirname "$0")/.."
tag=b13368
commit=7b923e60af99239b876f33c192b736623ab573cf
macos=14.0
made=Vendor/scribe/scribe
if [ -f "$made" ] && [ "$made" -nt Sources/Scribe/main.cpp ] && [ "$made" -nt scripts/build-scribe.sh ]; then exit; fi
root=$PWD; work="$root/.build/scribe"; source="$work/source"
mkdir -p "$work" Vendor/scribe
[ -d "$source" ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "$tag" https://github.com/ggml-org/llama.cpp.git "$source"
# A tag can be moved, a commit can't.
if [ "$(git -C "$source" rev-parse HEAD)" != "$commit" ] || [ -n "$(git -C "$source" status --porcelain)" ]; then
  echo "The source of llama.cpp is not the expected commit. Delete $source and try again." >&2; exit 1
fi
unset SDKROOT
{
  cmake -S "$source" -B "$work/out" -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET="$macos" \
    -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DGGML_BLAS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DLLAMA_OPENSSL=OFF \
    -DLLAMA_BUILD_MTMD=ON -DLLAMA_BUILD_COMMON=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_APP=OFF \
  && nice cmake --build "$work/out" --parallel "$(sysctl -n hw.perflevel0.physicalcpu)"
} > "$work/build.log" 2>&1 || { tail -20 "$work/build.log" >&2; exit 1; }
libraries=(); while IFS= read -r -d '' a; do libraries+=("$a"); done < <(find "$work/out" -name '*.a' -print0)
clang++ -std=c++17 -Oz -Wall -Wextra -arch arm64 -mmacosx-version-min="$macos" -isystem "$source/include" -isystem "$source/ggml/include" -isystem "$source/tools/mtmd" \
  Sources/Scribe/main.cpp "${libraries[@]}" -framework Metal -framework MetalKit -framework Foundation -framework Accelerate -Wl,-dead_strip -o "$work/scribe"
strip -x "$work/scribe"
# Not a pipe: grep -q stops at the first match, which can end nm early, and with pipefail that would look like no match.
calls=$(nm -u "$work/scribe")
if grep -qE '_(socket|connect|getaddrinfo|gethostbyname|CFSocketCreate|popen|system|posix_spawn|execv[pe]*)$' <<< "$calls"; then
  echo "The helper could go online or start other programs. Not used." >&2; exit 1
fi
{ cat "$source/LICENSE"; for l in "$source"/licenses/LICENSE-*; do [ -f "$l" ] && { echo; echo "$(basename "$l"):"; cat "$l"; }; done; } > Vendor/scribe/LICENSE
mv "$work/scribe" "$made"
