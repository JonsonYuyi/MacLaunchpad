#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Local packaging only. No uploads, Developer ID signing or notarization.
set -euo pipefail
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
. ./Tools/sparkle.sh
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
base="MacLaunchpad-$version"
archive="$base-source.zip"
image="$base-arm64.dmg"
mkdir -p .build dist
work="$(mktemp -d "$PWD/.build/package.XXXXXX")"
src="$work/$base"
disk="$work/image"
mkdir -p "$src"/{Sources,Tests,Tools,docs/images,Resources/{en,zh-Hans}.lproj} "$disk"

# Start from a clean tree. Never bundle a working app, custom icns or user layouts.
[[ -f "docs/RELEASE-$version.md" ]] || { echo "Missing release notes for $version" >&2; exit 1; }
files=(.gitignore Info.plist LICENSE NOTICE.txt INSTALL.txt README.md README.zh-CN.md
  CHANGELOG.md build.sh test.sh test-motion.sh
  Sources/*.swift Tests/*.swift Tests/UpdateServer.py Tools/{Icon,Gallery}.swift Tools/{gallery,package,localizations,sparkle,sign-release,test-updates}.sh
  Resources/{en,zh-Hans}.lproj/Localizable.strings
  docs/DEVELOPMENT.md docs/RELEASE-*.md docs/images/{home,home-en,folder,search}.png)
for f in "${files[@]}"; do
  [[ -f "$f" && ! -L "$f" ]] || { echo "Missing source file or symlink: $f" >&2; exit 1; }
  cp -X "$f" "$src/$f"
done
(
  cd "$work"
  zip -q -X -r "$archive" "$base"
  unzip -tq "$archive"
)
# Test and build exactly the files selected for the source archive.
(
  cd "$src"
  ./test.sh
  ./build.sh
)
ditto --norsrc --noextattr --noacl "$src/dist/MacLaunchpad.app" "$disk/MacLaunchpad.app"
codesign --verify --deep --strict "$disk/MacLaunchpad.app"
ln -s /Applications "$disk/Applications"
cp -X "$src/INSTALL.txt" "$src/NOTICE.txt" "$src/LICENSE" "$work/$archive" "$disk/"
(
  cd "$work"
  hdiutil create -quiet -fs HFS+ -volname "MacLaunchpad $version" -srcfolder "$disk" -format UDZO "$image"
  hdiutil verify -quiet "$image"
  shasum -a 256 "$image" "$archive" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt
)
cp -X "$work/$image" "$work/$archive" "$work/SHA256SUMS.txt" dist/
echo "Local release files in $PWD/dist"
