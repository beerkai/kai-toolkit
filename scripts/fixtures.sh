#!/usr/bin/env bash
# Donanımsız test klipleri ve sahte kamera kartı. CI'da `brew install ffmpeg` sonrası çalışır.
# Kullanım: scripts/fixtures.sh [çıktı-kökü]
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="${1:-Fixtures}"
mkdir -p "$ROOT/clips" "$ROOT/card/DCIM/100MEDIA"

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "ffmpeg yok. CI: brew install ffmpeg" >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 yok (loudnorm JSON ayrıştırması)." >&2
  exit 1
fi

# İki geçişli loudnorm. Sabit 997 Hz sinüs, stereo, hedef entegre LUFS.
render_tone() {
  local target="$1"
  local wav="$2"
  local tmp
  tmp="$(mktemp -d)"
  ffmpeg -y -hide_banner -loglevel error \
    -f lavfi -i "sine=frequency=997:sample_rate=48000:duration=3" \
    -ac 2 -c:a pcm_s24le "$tmp/in.wav"
  local measured mi mtp mlra mth
  measured="$(ffmpeg -hide_banner -i "$tmp/in.wav" \
    -af "loudnorm=I=${target}:TP=-2.0:LRA=7:print_format=json" \
    -f null - 2>&1 | python3 -c '
import json, sys
text = sys.stdin.read()
start = text.rfind("{")
end = text.rfind("}")
if start < 0 or end < start:
    sys.stderr.write(text)
    raise SystemExit("loudnorm JSON bulunamadı")
data = json.loads(text[start:end + 1])
print(data["input_i"], data["input_tp"], data["input_lra"], data["input_thresh"])
')"
  read -r mi mtp mlra mth <<<"$measured"
  ffmpeg -y -hide_banner -loglevel error -i "$tmp/in.wav" \
    -af "loudnorm=I=${target}:TP=-2.0:LRA=7:measured_I=${mi}:measured_TP=${mtp}:measured_LRA=${mlra}:measured_thresh=${mth}:linear=true:print_format=summary" \
    -c:a pcm_s24le "$wav"
  rm -rf "$tmp"
}

render_tone -23 "$ROOT/clips/tone-23.wav"
render_tone -14 "$ROOT/clips/tone-14.wav"

# ProRes 422 / MOV, 1080p25, PCM. Yayın (EBU R128) şablonuna yakın; ses -23 LUFS.
ffmpeg -y -hide_banner -loglevel error \
  -f lavfi -i "testsrc2=size=1920x1080:rate=25:duration=3" \
  -i "$ROOT/clips/tone-23.wav" \
  -map 0:v:0 -map 1:a:0 \
  -c:v prores_ks -profile:v 2 -pix_fmt yuv422p10le \
  -c:a pcm_s24le -ar 48000 -ac 2 -sample_fmt s32 \
  "$ROOT/clips/broadcast-23.mov"

# H.264 / MP4. Ses -14 LUFS kaynaktan gelir; AAC yeniden kodladığı için LUFS referansı bu dosya değildir.
ffmpeg -y -hide_banner -loglevel error \
  -f lavfi -i "testsrc2=size=1280x720:rate=25:duration=3" \
  -i "$ROOT/clips/tone-14.wav" \
  -map 0:v:0 -map 1:a:0 \
  -c:v libx264 -pix_fmt yuv420p -preset veryfast -crf 23 \
  -c:a aac -b:a 192k \
  -movflags +faststart \
  "$ROOT/clips/web-14.mp4"

CARD="$ROOT/card"
printf 'not-a-real-store' > "$CARD/.DS_Store"
printf 'not-a-real-store' > "$CARD/DCIM/.DS_Store"
printf 'not-a-real-store' > "$CARD/DCIM/100MEDIA/.DS_Store"
printf 'appledouble' > "$CARD/DCIM/100MEDIA/._C0001.MP4"
# Küçük sahte medya: yedekleme testi büyük ProRes kopyalamasın.
head -c 65536 /dev/urandom > "$CARD/DCIM/100MEDIA/C0001.MP4"
head -c 32768 /dev/urandom > "$CARD/DCIM/100MEDIA/C0002.MOV"
printf '<clip/>' > "$CARD/DCIM/100MEDIA/CLIPINFO.XML"

echo "fixtures hazır: $ROOT"
ls -la "$ROOT/clips" "$ROOT/card/DCIM/100MEDIA"
