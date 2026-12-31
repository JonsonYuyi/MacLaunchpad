#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Offscreen UI fixture with its own bundle, generated apps and no live trackpad.
set -euo pipefail
cd "$(dirname "$0")/.."
bundle="$PWD/.build/MacLaunchpadGallery.app/Contents"
mkdir -p "$bundle/MacOS" docs/images
cp Info.plist "$bundle/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.jonsonyuyi.MacLaunchpad.gallery "$bundle/Info.plist"
plutil -replace CFBundleExecutable -string Gallery "$bundle/Info.plist"
plutil -remove CFBundleIconFile "$bundle/Info.plist"
./Tools/localizations.sh "$bundle/Resources"
. ./Tools/sparkle.sh
prepare_sparkle
embed_sparkle "$bundle"
xcrun swiftc "${sparkle_flags[@]}" -D MOTION_TEST -D GALLERY -target arm64-apple-macosx15.0 \
    -module-cache-path "${TMPDIR:-/tmp/}MacLaunchpad-Modules" \
    Sources/*.swift Tools/Gallery.swift Tests/LanguageUITests.swift -o "$bundle/MacOS/Gallery"
"$bundle/MacOS/Gallery" -AppleLanguages '(zh-Hans)' zh-Hans
"$bundle/MacOS/Gallery" -AppleLanguages '(en)' en
