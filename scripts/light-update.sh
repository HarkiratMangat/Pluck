#!/bin/bash
# Packs a small update: the app without its reading models, which are two thirds of it and hardly ever change.
# Usage: scripts/light-update.sh dist/Pluck.app dist
# The name ends in a mark of the models that were left out. Pluck takes this file only when its own models carry the same mark,
# puts them in, and then checks the signature of the whole, which covers every file (Sources/Pluck/Updates/Updater.swift).
set -euo pipefail
app="${1:?which app?}"; to="${2:?which folder?}"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
mark=$(python3 - "$app/Contents/_CodeSignature/CodeResources" <<'P'
import base64, hashlib, plistlib, sys
files = plistlib.load(open(sys.argv[1], "rb"))["files2"]
lines = sorted(f"{k} {base64.b64encode(v['hash2']).decode()}" for k, v in files.items() if k.startswith("Resources/Models/"))
assert lines, "no models in the signature"
print(hashlib.sha256("\n".join(lines).encode()).hexdigest()[:16])
P
)
folder=$(mktemp -d); trap 'rm -rf "${folder:?}"' EXIT
cp -Rc "$app" "$folder/Pluck.app"
rm -r "$folder/Pluck.app/Contents/Resources/Models"
file="$to/in-app-update-$version-$mark.zip"
rm -f "$file"
ditto -c -k --sequesterRsrc --keepParent "$folder/Pluck.app" "$file"
echo "$file"
