#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copy only reviewed localization files. Never embed the personal icon.
set -euo pipefail
for language in en zh-Hans; do
  dir="$language.lproj"
  plutil -lint -s "Resources/$dir/Localizable.strings"
  mkdir -p "$1/$dir"
  cp -X "Resources/$dir/Localizable.strings" "$1/$dir/"
done
