#!/bin/bash
# Compiles and signs Sources/Keeper. Usage: scripts/make-keeper.sh <app id> <certificate sha1> <identity> <output>
# For Pluck's own certificate this ran once, into Resources/Helpers. Every release ships that file unchanged.
set -euo pipefail
cd "$(dirname "$0")/.."
clang -Os -Wall -Werror -arch arm64 -mmacosx-version-min=14.0 -DSERVICE="\"$1.history\"" \
  -DCALLER="\"identifier \\\"$1\\\" and certificate leaf = H\\\"$2\\\"\"" \
  Sources/Keeper/keeper.c -framework Security -framework CoreFoundation -o "$4"
strip -x "$4"
codesign --force --options runtime --sign "$3" --identifier app.pluck.keeper "$4" 2>/dev/null
