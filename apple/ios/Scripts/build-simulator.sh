#!/usr/bin/env bash
# Билд за iOS Simulator без подпис. Изберете симулатор с SIMULATOR_NAME (по подразбиране: iPhone 15).
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d Probujdane.xcodeproj ]; then
    ./Scripts/generate.sh
fi

SIM_NAME="${SIMULATOR_NAME:-iPhone 15}"
DEST="platform=iOS Simulator,name=${SIM_NAME}"

echo "Билд за: ${DEST}"
xcodebuild \
    -project Probujdane.xcodeproj \
    -scheme Probujdane \
    -configuration Debug \
    -destination "${DEST}" \
    -derivedDataPath build \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    build
