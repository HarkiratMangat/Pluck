#!/bin/bash
# Compiles and signs Sources/Keeper as an XPC service. Usage: scripts/make-keeper.sh <app id> <certificate sha1> <identity> <folder>
# For Pluck's own certificate this ran once, into Resources/Helpers. Every release ships those files unchanged.
set -euo pipefail
cd "$(dirname "$0")/.."
id="$1.keeper"; out="$4/$id.xpc"
rm -rf "$out"; mkdir -p "$out/Contents/MacOS"
clang -Os -Wall -Werror -fno-objc-arc -arch arm64 -mmacosx-version-min=14.0 -DSERVICE="\"$1.history.key\"" \
  -DCALLER="\"identifier \\\"$1\\\" and certificate leaf = H\\\"$2\\\" and info[PluckHistory] = \\\"1\\\"\"" \
  Sources/Keeper/keeper.c -framework Security -framework CoreFoundation -o "$out/Contents/MacOS/keeper"
strip -x "$out/Contents/MacOS/keeper"
cat > "$out/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleName</key><string>Pluck Keeper</string>
  <key>CFBundleExecutable</key><string>keeper</string>
  <key>CFBundlePackageType</key><string>XPC!</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>XPCService</key><dict><key>ServiceType</key><string>Application</string><key>JoinExistingSession</key><true/></dict>
</dict></plist>
PLIST
codesign --force --options runtime --sign "$3" --identifier "$id" "$out" 2>/dev/null
