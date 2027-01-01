#!/usr/bin/env bash
# Генерира Probujdane.xcodeproj от project.yml (изисква xcodegen: brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "xcodegen не е намерен. Инсталирай с: brew install xcodegen" >&2
    exit 1
fi

# Големите архиви с данни не са в git — свалят се при първи билд (вж. data/manifest.json)
RES="Sources/Probujdane/Resources"
if [ ! -f "$RES/besedi_sqlite.zip" ] || [ ! -f "$RES/beinsabg_extra.zip" ]; then
    echo "Липсват архиви с данни — свалям ги от GitHub Releases…"
    "$(dirname "$0")/../../../scripts/fetch-data.sh"
fi

xcodegen generate --spec project.yml
echo "Готово: Probujdane.xcodeproj"
