#!/usr/bin/env bash
# macos-15 runner'da pencereyi süreç içinden çizer. Ekran Kaydı izni gerekmez.
# Tetik: kurulum paketinden sonra açık/koyu kareler.
# 2026-12-03: Screenshots işi 15 dk'da adım çalışmadan iptal oldu; yalnız bu iş yeniden açılır.
# Kullanım: scripts/screenshots.sh [çıktı-klasörü]
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-screenshots-out}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
APP="${APP:-dist/KaiToolkit.app}"
BIN="$APP/Contents/MacOS/KaiToolkit"

if [[ ! -x "$BIN" ]]; then
  echo "Önce .app gerekli: $APP" >&2
  exit 1
fi

xattr -cr "$APP" 2>/dev/null || true
rm -f "$OUT/READY" "$OUT/DONE" "$OUT/ERROR.txt" "$OUT/app.log"
export NSUnbufferedIO=YES

echo "▶︎ Anlık görüntü → $OUT"
KAITOOLKIT_SNAPSHOT_DIR="$OUT" "$BIN" >"$OUT/app.log" 2>&1 &
PID=$!

for _ in $(seq 1 150); do
  if [[ -f "$OUT/READY" || -f "$OUT/ERROR.txt" ]]; then
    break
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "uygulama erken çıktı" >&2
    break
  fi
  sleep 1
done

if [[ -f "$OUT/ERROR.txt" ]]; then
  echo "snapshot ERROR:" >&2
  cat "$OUT/ERROR.txt" >&2
fi
touch "$OUT/DONE"
if kill -0 "$PID" 2>/dev/null; then
  for _ in $(seq 1 20); do
    kill -0 "$PID" 2>/dev/null || break
    sleep 0.5
  done
  kill "$PID" 2>/dev/null || true
  wait "$PID" 2>/dev/null || true
fi

if [[ -f Resources/Icon/AppIcon-1024.png ]]; then
  cp Resources/Icon/AppIcon-1024.png "$OUT/app-icon-1024.png"
fi

fail=0
for f in offload.png offload-dark.png offload-bitti.png offload-bitti-dark.png \
         donustur.png donustur-dark.png teslim.png teslim-dark.png \
         proje.png proje-dark.png adlandir.png adlandir-dark.png \
         altyazi.png altyazi-dark.png belgelendirme.png belgelendirme-dark.png \
         ayarlar-general.png ayarlar-general-dark.png \
         ayarlar-backup.png ayarlar-backup-dark.png \
         ayarlar-convert.png ayarlar-convert-dark.png \
         ayarlar-tools.png ayarlar-tools-dark.png \
         ayarlar-appearance.png ayarlar-appearance-dark.png ayarlar-pencere.png; do
  if [[ -f "$OUT/$f" ]]; then
    sz=$(wc -c < "$OUT/$f" | tr -d ' ')
    echo "$f $sz bytes"
    if [[ "$sz" -lt 8000 ]]; then
      echo "$f çok küçük" >&2
      fail=1
    fi
  else
    echo "$f EKSİK" >&2
    fail=1
  fi
done

if [[ ! -f "$OUT/SETTINGS_OPENED" ]]; then
  echo "SETTINGS_OPENED EKSİK — Ayarlar düğmesi pencere açmadı" >&2
  fail=1
fi

if [[ "$fail" -ne 0 ]]; then
  echo "app.log:" >&2
  tail -80 "$OUT/app.log" >&2 || true
  exit 1
fi
echo "✅ ekran görüntüleri hazır"
