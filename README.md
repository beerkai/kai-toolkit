# Kai Toolkit

Prodüksiyon ekipleri için yerel, açık kaynak macOS araç kutusu — Kai Dept. Co.

*Local, open-source macOS toolkit for film & video production: verified card offload, transcoding,
delivery QC with loudness, project folders, batch rename and on-device subtitles.*

| Araç | Ne yapar |
|---|---|
| **Kart Yedekle** | Kartı birden çok diske kopyalar, xxHash64 ile geri okuyarak doğrular, ASC MHL yazar, "formatlanabilir" der |
| **Dönüştür** | H.264, HEVC, ProRes, WAV, MP3, GIF… Apple motoru (donanım hızlandırmalı) + isteğe bağlı FFmpeg |
| **Teslim Kontrol** | Codec, çözünürlük, fps, ses ve **LUFS** değerlerini YouTube / Reels / EBU R128 / müşteri şartnamesiyle karşılaştırır |
| **Proje Kur** | Müşteri + proje → standart klasör ağacı |
| **Yeniden Adlandır** | Desenle toplu adlandırma, önizleme, çakışma kontrolü, geri alma kaydı |
| **Altyazı** | Cihazda Whisper ile SRT *(yakında)* |

## Kurulum
1. [Releases](../../releases/latest) sayfasından `KaiToolkit-x.y.z.dmg` indir, uygulamayı Applications'a sürükle.
2. İlk açılışta macOS uyarı verirse: **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç**
   (uygulama Apple tarafından notarize edilmedi).

macOS 14 Sonoma veya üstü. Apple Silicon ve Intel.

## FFmpeg hakkında
Kai Toolkit FFmpeg içermez. Apple motorunun desteklemediği bir dönüşüm seçtiğinde uygulama FFmpeg'i
üreticisinden (OSXExperts, Apple Silicon) indirmeyi teklif eder; dosya sabitlenmiş SHA-256 ile doğrulanır ve
`~/Library/Application Support/KaiToolkit/Tools` içine konur. Homebrew ile kurulu FFmpeg de otomatik bulunur.
FFmpeg GPL lisanslıdır. Ayrıntı: [THIRD_PARTY.md](THIRD_PARTY.md).

## Geliştirme
Xcode projesi yok; saf Swift Package. Derleme GitHub Actions'ta yapılır (`.github/workflows/build.yml`).
- `KaiCore` saf Swift'tir ve testlidir (Linux'ta da çalışır).
- Mimari: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · Özellikler: [docs/SPEC.md](docs/SPEC.md) · Yol haritası: [docs/TASKS.md](docs/TASKS.md)

Yerelde denemek istersen: `swift test` ve `scripts/bundle.sh`.

## Lisans
MIT — bkz. [LICENSE](LICENSE).
