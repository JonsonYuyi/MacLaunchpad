#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
./Tools/localizations.sh .build
xcrun swiftc -target arm64-apple-macosx15.0 -module-cache-path "${TMPDIR:-/tmp/}MacLaunchpad-Modules" Sources/{Localization,Layout,Catalog,PageMotion,FourFingerGesture,TrackpadInput,DesktopReturn}.swift Tests/{LocalizationTests,LayoutTests,GestureTests}.swift -o .build/LayoutTests
.build/LayoutTests "$@"
