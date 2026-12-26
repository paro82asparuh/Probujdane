#!/usr/bin/env bash
# Билд за macOS (adhoc подпис — без keychain/team). Резултат: build/Build/Products/Debug/Probujdane.app
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d Probujdane.xcodeproj ]; then
    ./Scripts/generate.sh
fi

xcodebuild \
    -project Probujdane.xcodeproj \
    -scheme Probujdane \
    -configuration Debug \
    -destination "platform=macOS" \
    -derivedDataPath build \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="-" \
    DEVELOPMENT_TEAM="" \
    build
