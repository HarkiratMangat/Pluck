#!/bin/bash
# Compiles a product and prints only what matters. Usage: scripts/build.sh [Pluck|PluckBench]
set -uo pipefail
cd "$(dirname "$0")/.." || exit
scripts/build-runtime.sh || exit 1
# The macOS 27 SDK needs Xcode's macro plugins for SwiftUI; the 26 SDK builds with the Command Line Tools alone.
if [ -z "${SDKROOT:-}" ] && [ ! -d /Applications/Xcode.app ]; then
  sdk=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk 2>/dev/null | sort -V | tail -1)
  [ -n "$sdk" ] && export SDKROOT="$sdk"
fi
log=$(mktemp)
swift build -c release --product "${1:-Pluck}" >"$log" 2>&1
status=$?
sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E '\.(swift|c|h):[0-9]+:[0-9]+: (error|warning):|^ld: |Undefined|^error: [^S]' | sort -u | sed "s|$PWD/||" | cut -c1-260 | head -40
rm -f "$log"
exit $status
