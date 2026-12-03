#!/usr/bin/env bash
# SwiftPM çıktısını çift tıklanabilir bir .app paketine çevirir.
# GitHub Actions (macOS) üzerinde çalışır; yerelde çalıştırmak zorunlu değil.
# Kullanım: scripts/bundle.sh <sürüm> <build>
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.1.0}"
BUILD="${2:-1}"
NAME="KaiToolkit"
APP="dist/${NAME}.app"

if [[ "$(uname)" == "Darwin" ]]; then
  echo "▶︎ Uygulama ikonu üretiliyor…"
  bash scripts/make-icon.sh
fi

# Tek komutta iki --arch, argmax-oss-swift'in aynı hedefe bakan iki CLI ürününde
# SwiftPM 6.1'i "duplicate key ArgmaxCLI" ile düşürüyor. Mimariler ayrı derlenir.
echo "▶︎ arm64 release derleniyor…"
swift build -c release --arch arm64
echo "▶︎ x86_64 release derleniyor…"
swift build -c release --arch x86_64
ARM="$(swift build -c release --arch arm64 --show-bin-path)"
X64="$(swift build -c release --arch x86_64 --show-bin-path)"
BIN_DIR="$(mktemp -d)"
lipo -create "$ARM/$NAME" "$X64/$NAME" -output "$BIN_DIR/$NAME"
chmod +x "$BIN_DIR/$NAME"
find "$ARM" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$BIN_DIR/" \;

echo "▶︎ .app paketi oluşturuluyor…"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$NAME" "$APP/Contents/MacOS/$NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# İkon (UI-6 ile eklenecek): Resources/AppIcon.icns varsa kopyala.
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" || true
fi
# Paketlenen fontlar (OFL) varsa.
if [ -d Resources/Fonts ]; then
  mkdir -p "$APP/Contents/Resources/Fonts"
  cp Resources/Fonts/* "$APP/Contents/Resources/Fonts/"
fi
# SwiftPM kaynak paketleri (varsa).
find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"

echo "▶︎ Ad-hoc imzalanıyor…"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"

echo "▶︎ Zip…"
(cd dist && ditto -c -k --keepParent "${NAME}.app" "${NAME}-${VERSION}.zip")
echo "✅ dist/${NAME}-${VERSION}.zip"
