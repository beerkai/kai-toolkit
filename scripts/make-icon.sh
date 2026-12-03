#!/usr/bin/env bash
# CI'da ikon üretir. Çıktı: Resources/AppIcon.icns ve Resources/Icon/.
set -euo pipefail
cd "$(dirname "$0")/.."

BIN="$(mktemp)"
swiftc -O scripts/make-icon.swift -o "$BIN"
"$BIN" "Resources/Icon"
rm -f "$BIN"
iconutil -c icns "Resources/Icon/AppIcon.iconset" -o "Resources/AppIcon.icns"
echo "✅ Resources/AppIcon.icns"
