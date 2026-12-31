#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
# 通过 Launch Services 启动独立测试应用，以便验证真实的前台切换和再次打开。
bundle="$PWD/.build/LaunchpadMotionTest.app"
mkdir -p "$bundle/Contents/MacOS"
./Tools/localizations.sh "$bundle/Contents/Resources"
plist="$bundle/Contents/Info.plist"
cp Info.plist "$plist"
plutil -replace CFBundleIdentifier -string io.github.jonsonyuyi.MacLaunchpad.motion-test "$plist"
plutil -replace CFBundleName -string LaunchpadMotionTest "$plist"
plutil -replace CFBundleDisplayName -string "启动台测试" "$plist"
plutil -replace CFBundleExecutable -string MotionTest "$plist"
plutil -remove CFBundleIconFile "$plist"
. ./Tools/sparkle.sh
prepare_sparkle
embed_sparkle "$bundle/Contents"
xcrun swiftc "${sparkle_flags[@]}" -target arm64-apple-macosx15.0 -D MOTION_TEST -module-cache-path "${TMPDIR:-/tmp/}MacLaunchpad-Modules" Sources/*.swift Tests/MotionTest.swift Tests/FolderDragTests.swift -o "$bundle/Contents/MacOS/MotionTest"
codesign --force -s - "$bundle"
log="$(mktemp -d "$PWD/.build/motion.XXXXXX")/result.log"
open -W --stdout "$log" --stderr "$log.err" "$bundle" --args "$@"
cat "$log"
if [[ -f "$log.err" ]]; then cat "$log.err" >&2; fi
grep -q '^PASS all GUI checks$' "$log"
