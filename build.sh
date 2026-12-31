#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")"
cache="${TMPDIR:-/tmp/}MacLaunchpad-Modules"
mkdir -p .build dist
work="$(mktemp -d "$PWD/.build/build.XXXXXX")"
app="$work/MacLaunchpad.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res" "$work/Launchpad.iconset"
plutil -lint Info.plist
cp Info.plist "$app/Contents/Info.plist"
cp LICENSE NOTICE.txt "$res/"
./Tools/localizations.sh "$res"
. ./Tools/sparkle.sh
prepare_sparkle
embed_sparkle "$app/Contents"
xcrun swiftc "${sparkle_flags[@]}" -O -whole-module-optimization -target arm64-apple-macosx15.0 \
  -module-cache-path "$cache" Sources/*.swift -o "$app/Contents/MacOS/MacLaunchpad"
# Only transparent tiles go into the installed app. Keep the standalone plate for the web.
xcrun swift -module-cache-path "$cache" Tools/Icon.swift "$work/Launchpad.iconset" dock
iconutil -c icns "$work/Launchpad.iconset" -o "$res/Launchpad.icns"
codesign -s - --force "$app"
codesign --verify --strict --verbose=2 "$app"
if [[ -e dist/MacLaunchpad.app ]]; then
  mv dist/MacLaunchpad.app "$work/previous.app"
fi
mv "$app" dist/MacLaunchpad.app
echo "Built $PWD/dist/MacLaunchpad.app"
