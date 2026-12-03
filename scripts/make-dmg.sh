#!/usr/bin/env bash
# İmzasız DMG: uygulama + Applications kısayolu, sade arka plan.
# Kullanım: scripts/make-dmg.sh <sürüm>
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.1.0}"
NAME="KaiToolkit"
APP="dist/${NAME}.app"
OUT="dist/${NAME}-${VERSION}.dmg"
VOL="Kai Toolkit"

[[ -d "$APP" ]] || { echo "Önce .app gerekli: $APP" >&2; exit 1; }

STAGE="$(mktemp -d)"
BG="$STAGE/.background"
mkdir -p "$BG"
cp -R "$APP" "$STAGE/${NAME}.app"
ln -s /Applications "$STAGE/Applications"
if [[ -f Resources/AppIcon.icns ]]; then
  cp Resources/AppIcon.icns "$STAGE/.VolumeIcon.icns"
  if command -v SetFile >/dev/null; then
    SetFile -a C "$STAGE" || true
  fi
fi

if [[ "$(uname)" == "Darwin" ]]; then
  BIN="$(mktemp)"
  swiftc -O scripts/dmg-background.swift -o "$BIN"
  "$BIN" "$BG/background.png"
  rm -f "$BIN"
fi

TMP="dist/kai-rw.dmg"
rm -f "$TMP" "$OUT"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDRW "$TMP" >/dev/null

MOUNT="$(hdiutil attach -readwrite -noverify -noautoopen "$TMP" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
if [[ -n "${MOUNT:-}" && -d "$MOUNT" ]]; then
  mkdir -p "$MOUNT/.background"
  cp "$BG/background.png" "$MOUNT/.background/background.png" 2>/dev/null || true
  if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "$MOUNT/.VolumeIcon.icns"
    if command -v SetFile >/dev/null; then
      SetFile -a C "$MOUNT" || true
    fi
  fi
  osascript <<APPLESCRIPT || true
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 628}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set background picture of viewOptions to file ".background:background.png"
    set position of item "${NAME}.app" of container window to {180, 198}
    set position of item "Applications" of container window to {460, 198}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
  hdiutil detach "$MOUNT" >/dev/null || true
fi

ok=0
for _ in 1 2 3; do
  if hdiutil convert "$TMP" -format UDZO -ov -o "$OUT" >/dev/null; then
    ok=1
    break
  fi
  sleep 3
done
[[ "$ok" == 1 ]] || { echo "DMG dönüştürülemedi" >&2; exit 1; }
rm -f "$TMP"
rm -rf "$STAGE"
echo "✅ $OUT"
