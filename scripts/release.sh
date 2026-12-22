#!/bin/bash
# Builds, checks and zips a release. Usage: scripts/release.sh 1.2.0
# The certificate has to stay the same from one release to the next: Pluck installs only updates signed with its own.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?which version?}"
grep -q "^## $version" CHANGELOG.md || { echo "CHANGELOG.md has no entry for $version." >&2; exit 1; }
VERSION="$version" SIGN_IDENTITY="${SIGN_IDENTITY:-Pluck}" scripts/make-app.sh
scripts/build.sh PluckBench
for model in balanced fast; do .build/out/Products/Release/PluckBench "Models/$model" --check; done
rm -f "dist/Pluck-$version.zip"
ditto -c -k --sequesterRsrc --keepParent dist/Pluck.app "dist/Pluck-$version.zip"
shasum -a 256 "dist/Pluck-$version.zip"
