#!/bin/bash
# Builds, checks and zips a release. Usage: scripts/release.sh 1.2.0
# The certificate has to stay the same from one release to the next: Pluck installs only updates signed with its own.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?which version?}"
grep -q "^## $version" CHANGELOG.md || { echo "CHANGELOG.md has no entry for $version." >&2; exit 1; }
# See Sources/Keeper: with another key service nobody could open their history.
keeper=$(codesign -dvvv Resources/Helpers/app.pluck.mac.keeper.xpc 2>&1)
[[ $'\n'"$keeper"$'\n' == *$'\nCDHash=a0b0feec179a8af3d466259c22cb4e9247ae5342\n'* ]] && codesign --verify --strict Resources/Helpers/app.pluck.mac.keeper.xpc || { echo "The key service has changed. Restore it." >&2; exit 1; }
VERSION="$version" SIGN_IDENTITY="${SIGN_IDENTITY:-Pluck}" scripts/make-app.sh
scripts/build.sh PluckBench
.build/out/Products/Release/PluckBench Models/balanced Models/fast --check
# Nothing in the app may know an address to report to.
if grep -rlaE 'events\.data\.microsoft|OneCollector' dist/Pluck.app; then echo "Telemetry code in the app." >&2; exit 1; fi
rm -f "dist/Pluck-$version.zip"
ditto -c -k --sequesterRsrc --keepParent dist/Pluck.app "dist/Pluck-$version.zip"
rm -f dist/in-app-update-*.zip
light=$(scripts/light-update.sh dist/Pluck.app dist)
# Both go to the release. People download the first, and Pluck itself takes the second when it can.
shasum -a 256 "dist/Pluck-$version.zip" "$light"
