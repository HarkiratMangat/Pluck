#!/bin/bash
# Builds Pluck.app into dist/. Usage: scripts/make-app.sh
#   SIGN_IDENTITY="name"  sign with a certificate from your keychain, so macOS keeps the screen recording
#                         permission when you rebuild. Without it the app is signed ad hoc.
#   REHEARSAL=1           a debug build with a test driver, kept apart from the real app and its data. Called Pluck Nightly,
#                         with a dark icon.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${VERSION:-$(sed -nE 's/^## ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' CHANGELOG.md | head -1)}"
if [ -z "${SDKROOT:-}" ] && [ ! -d /Applications/Xcode.app ]; then
  sdk=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.[0-9]*.sdk 2>/dev/null | sort -V | tail -1)
  [ -n "$sdk" ] && export SDKROOT="$sdk"
fi

if [ -n "${REHEARSAL:-}" ]; then
  # Stops on an error, or the last build that worked would be packed instead.
  log=$(mktemp)
  swift build --product Pluck -Xswiftc -O >"$log" 2>&1 || { sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E 'error' | sort -u | cut -c1-260 >&2; rm -f "$log"; exit 1; }
  rm -f "$log"
  binary="$(swift build --show-bin-path 2>/dev/null)/Pluck"; app=.build/rehearsal/Pluck.app; id=app.pluck.rehearsal; name="Pluck Nightly"; look=night; icon=.build/NightIcon.icns
else
  scripts/build.sh Pluck
  binary="$(swift build -c release --show-bin-path 2>/dev/null)/Pluck"; app=dist/Pluck.app; id=app.pluck.mac; name=Pluck; look=paper; icon=Resources/AppIcon.icns
fi

scripts/build-scribe.sh

if [ ! -f $icon ] || [ scripts/icon.swift -nt $icon ]; then
  set_dir=$(mktemp -d)/AppIcon.iconset
  swift scripts/icon.swift "$set_dir" $look
  if command -v pngquant >/dev/null; then scripts/pack-icon.py "$set_dir" $icon; else iconutil -c icns "$set_dir" -o $icon; fi
  rm -rf "$(dirname "$set_dir")"
fi

rm -rf "$app"
mkdir -p "$app/Contents/"{MacOS,Helpers,Resources/Models}
cp Vendor/scribe/scribe "$app/Contents/Helpers/scribe"
cp "$binary" "$app/Contents/MacOS/Pluck"
cp -R Models/balanced Models/fast Models/scripts "$app/Contents/Resources/Models/"
cp $icon "$app/Contents/Resources/AppIcon.icns"
cp Resources/Sounds/Failed.flac CHANGELOG.md Resources/pluck "$app/Contents/Resources/"  # The changelog is what the Updates tab shows.
{
  echo "Pluck, copyright 2026 Harkirat Mangat, GNU General Public License, version 3 or later."
  echo "Source code: https://github.com/HarkiratMangat/Pluck"
  echo; cat LICENSE; echo
  echo "PP-OCRv6 and PP-OCRv5 models, copyright PaddlePaddle Authors, Apache License 2.0. Modified for Pluck: the graphs were"
  echo "rewritten, the weights are stored in 16 bits, and the last layer of the PP-OCRv6 readers was taught new letters and symbols."
  echo "indic-tiny-ocr, by sulabhkatiyar, Apache License 2.0, reads the scripts of India. Modified for Pluck: the graph was rewritten, and"
  echo "the weights are stored in 16 bits."
  echo "Myna OCR, by greasebird, Apache License 2.0, reads Hebrew and Georgian. Modified for Pluck: the graph was written anew, the"
  echo "weights are stored in 16 bits, and the characters Pluck doesn't ask it for were left out. Its own notice:"
  echo; cat Models/NOTICE
  echo; cat Models/LICENSE
  echo; echo "ONNX Runtime, copyright Microsoft Corporation, MIT License."
  echo; cat Vendor/onnxruntime/LICENSE Vendor/onnxruntime/ThirdPartyNotices.txt
  echo; echo "llama.cpp, copyright 2023-2026 The ggml authors, MIT License. It runs the extra reader for handwriting. The reader itself,"
  echo "PaddleOCR-VL, copyright PaddlePaddle Authors, Apache License 2.0, isn't part of Pluck. Pluck downloads it when you ask for it."
  echo "PP-FormulaNet_plus-S, copyright PaddlePaddle Authors, Apache License 2.0, isn't part of Pluck either. Modified for Pluck: its numbers"
  echo "were stored in 8 bits, and its words as a plain list."
  echo; cat Vendor/scribe/LICENSE
  echo; echo "The sound for a problem is made from \"UI click - bubble pop\" by Brukowskij."
} > "$app/Contents/Resources/Licenses.txt"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleExecutable</key><string>Pluck</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <!-- Asked for by the history service. Never in a build that turns off any part of the hardened runtime. -->
  <key>PluckHistory</key><string>1</string>
  <!-- Memory the models used goes straight back to the system when they close, about 100 MB. -->
  <key>LSEnvironment</key><dict><key>MallocSpaceEfficient</key><string>1</string></dict>
  <key>LSMultipleInstancesProhibited</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSScreenCaptureUsageDescription</key><string>Pluck reads the text in the area you select.</string>
  <key>UTExportedTypeDeclarations</key><array><dict>
    <key>UTTypeIdentifier</key><string>app.pluck.settings</string>
    <key>UTTypeDescription</key><string>Pluck settings</string>
    <key>UTTypeConformsTo</key><array><string>public.json</string></array>
    <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>plucksettings</string></array></dict>
  </dict></array>
  <!-- Under Open With in the Finder, and never the first choice: "Alternate" stands behind every app that is meant for the file. With "None" Pluck isn't offered at all. -->
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Image</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>public.image</string></array>
  </dict><dict>
    <key>CFBundleTypeName</key><string>PDF</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>com.adobe.pdf</string></array>
  </dict></array>
</dict></plist>
PLIST

[ -n "${REHEARSAL:-}" ] || strip -x "$app/Contents/MacOS/Pluck"
# With the Command Line Tools, SwiftPM writes down the oldest macOS Pluck runs on as the SDK it was built with, and macOS
# then gives it the look of that year. This is the one it really was.
built_with=$(/usr/libexec/PlistBuddy -c "Print :Version" "${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}/SDKSettings.plist")
xcrun vtool -set-build-version macos 14.0 "$built_with" -replace -output "$app/Contents/MacOS/Pluck.new" "$app/Contents/MacOS/Pluck" 2>/dev/null
mv "$app/Contents/MacOS/Pluck.new" "$app/Contents/MacOS/Pluck"
[ "$(otool -l "$app/Contents/MacOS/Pluck" | awk '$1 == "sdk" { print $2; exit }')" = "$built_with" ] || { echo "The SDK could not be written into Pluck." >&2; exit 1; }
identity="${SIGN_IDENTITY:--}"

# The service that holds the key to history. Pluck's own releases all carry the same files, signed once, because the keychain
# knows it by its exact contents: see Sources/Keeper. Rebuilding it would lock everyone out of their history.
if [ "$identity" != "-" ]; then
  mkdir -p "$app/Contents/XPCServices"
  leaf=$(security find-certificate -c "$identity" -p | openssl x509 -outform der | shasum | cut -c1-40)
  if [ -z "${REHEARSAL:-}" ] && grep -q "$leaf" Resources/Helpers/certificate 2>/dev/null; then
    cp -R "Resources/Helpers/$id.keeper.xpc" "$app/Contents/XPCServices/"
  else
    scripts/make-keeper.sh "$id" "$leaf" "$identity" "$app/Contents/XPCServices"
  fi
  codesign --verify --strict "$app/Contents/XPCServices/$id.keeper.xpc"
fi

codesign --force --options runtime --sign "$identity" --identifier "$id.scribe" "$app/Contents/Helpers/scribe" 2>/dev/null
codesign --force --options runtime --sign "$identity" --identifier "$id" "$app" 2>/dev/null
codesign --verify --strict "$app"
echo "$app ($(du -sh "$app" | cut -f1 | tr -d ' '))"
