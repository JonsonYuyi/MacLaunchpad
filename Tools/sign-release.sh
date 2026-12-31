#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Maintainer command. Only sign a locally reviewed package. Never upload here.
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/sparkle.sh
prepare_sparkle
account=io.github.jonsonyuyi.MacLaunchpad.updates
version="$(plutil -extract CFBundleShortVersionString raw Info.plist)"
build="$(plutil -extract CFBundleVersion raw Info.plist)"
public="$(plutil -extract SUPublicEDKey raw Info.plist)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[0-9]+$ ]]
base="MacLaunchpad-$version-arm64"
prefix="https://github.com/JonsonYuyi/MacLaunchpad/releases/download/v$version/"
[[ "$("$sparkle/bin/generate_keys" --account "$account" -p)" == "$public" ]] || {
  echo 'The signing key for this project is unavailable or does not match.' >&2
  exit 1
}
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
unzip -p "dist/MacLaunchpad-$version-source.zip" "MacLaunchpad-$version/Info.plist" | cmp - Info.plist
work="$(mktemp -d "$PWD/.build/feed.XXXXXX")"
trap 'rm -rf "$work"' EXIT
cp -X "dist/$base.dmg" "$work/"
awk -v version="$version" '/^## / { if(found) exit; found=($2==version); next } found && /^- /' CHANGELOG.md > "$work/$base.md"
[[ -s "$work/$base.md" ]]
"$sparkle/bin/generate_appcast" --account "$account" --embed-release-notes --maximum-deltas 0 \
    --download-url-prefix "$prefix" "$work"
xml="$work/appcast.xml"
grep -Fq '<sparkle:bundleIdentifier>io.github.jonsonyuyi.MacLaunchpad</sparkle:bundleIdentifier>' "$xml"
grep -Fq "<sparkle:version>$build</sparkle:version>" "$xml"
grep -Fq "url=\"$prefix$base.dmg\"" "$xml"
grep -Fq 'sparkle:edSignature=' "$xml"
cp -X "$xml" dist/appcast.xml
echo "Signed feed in dist/appcast.xml. Publish the verified DMG before the feed."
