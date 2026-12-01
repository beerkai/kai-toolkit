#!/usr/bin/env bash
# İmzasız, sade DMG: uygulama + Applications kısayolu. (Arka planlı DMG: UI-6.)
# Kullanım: scripts/make-dmg.sh <sürüm>
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.1.0}"
NAME="KaiToolkit"
APP="dist/${NAME}.app"
OUT="dist/${NAME}-${VERSION}.dmg"

[[ -d "$APP" ]] || { echo "Önce .app gerekli: $APP" >&2; exit 1; }

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT"
hdiutil create -volname "Kai Toolkit" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
rm -rf "$STAGE"
echo "✅ $OUT"
