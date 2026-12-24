#!/usr/bin/env bash
# Генерира Probujdane.xcodeproj от project.yml (изисква xcodegen: brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "xcodegen не е намерен. Инсталирай с: brew install xcodegen" >&2
    exit 1
fi

xcodegen generate --spec project.yml
echo "Готово: Probujdane.xcodeproj"
