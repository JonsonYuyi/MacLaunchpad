#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Source from the project root. The release build and its nested source build share a verified archive.
sparkle_version=2.11.2
sparkle_digest=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
export MACLAUNCHPAD_DEPS="${MACLAUNCHPAD_DEPS:-$PWD/.build/Dependencies}"
sparkle="$MACLAUNCHPAD_DEPS/Sparkle-$sparkle_version"
sparkle_flags=(-F "$sparkle" -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')

prepare_sparkle() {
    local archive="$sparkle.tar.xz" url
    mkdir -p "$MACLAUNCHPAD_DEPS"
    if [[ ! -f "$archive" ]]; then
        url="https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
        curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 --connect-timeout 15 -o "$archive.part" "$url"
        mv "$archive.part" "$archive"
    fi
    echo "$sparkle_digest  $archive" | shasum -a 256 -c -
    mkdir -p "$sparkle"
    tar -xf "$archive" -C "$sparkle" ./Sparkle.framework ./LICENSE ./bin/sign_update ./bin/generate_keys ./bin/generate_appcast
    codesign --verify --deep --strict "$sparkle/Sparkle.framework"
}

embed_sparkle() {
    local contents="$1"
    mkdir -p "$contents"/{Frameworks,Resources}
    ditto --norsrc --noextattr --noacl "$sparkle/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
    cp -X "$sparkle/LICENSE" "$contents/Resources/Sparkle-LICENSE.txt"
}
