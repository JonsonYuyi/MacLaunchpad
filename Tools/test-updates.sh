#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/sparkle.sh
prepare_sparkle
temp_root="${TMPDIR:-/tmp}"
work="$(mktemp -d "${temp_root%/}/MacLaunchpad-update-test.XXXXXX")"
trap 'rm -f "$work/private"' EXIT
contents="$work/UpdateTest.app/Contents"
mkdir -p "$contents/MacOS"
embed_sparkle "$contents"
./Tools/localizations.sh "$contents/Resources"
cache="${TMPDIR:-/tmp/}MacLaunchpad-Modules"
xcrun swiftc "${sparkle_flags[@]}" -target arm64-apple-macosx15.0 -module-cache-path "$cache" \
    Sources/{SoftwareUpdates,Localization}.swift Tests/UpdateTests.swift -o "$contents/MacOS/UpdateTest"
# Only an ephemeral test key is used for the loopback feed.
umask 077
xcrun swift -module-cache-path "$cache" - "$work" <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for (name, data) in [("private",key.rawRepresentation), ("public",key.publicKey.rawRepresentation)] {
    try data.base64EncodedData().write(to: folder.appendingPathComponent(name))
}
SWIFT
python3 Tests/UpdateServer.py "$work" "$sparkle"
rm -rf "$work"
