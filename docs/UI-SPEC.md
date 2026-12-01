# Arayüz şartnamesi — Yön A "Native Klasik"

Referans tasarım: https://claude.ai/artifact/MfSdyGyTfYi2dAEqqtMyo8 (artboard "A · Native Klasik").
İlke: **macOS'un kendi uygulaması gibi görünmeli.** Sistem renkleri, sistem fontu, standart kontroller.
Özel çizim yalnızca kart kutuları, bırakma alanı, ilerleme paneli ve rozetlerde.

## Renk — karar açık
Vurgu rengi henüz kesinleşmedi. Bu yüzden **tek bir token** üzerinden yönetilir ve kullanıcı seçebilir:

| `AppAccent` | Değer | Not |
|---|---|---|
| `.system` (varsayılan) | `Color.accentColor` | Kullanıcının macOS vurgu rengini izler — en "native" seçenek |
| `.kaiGold` | `#8A6D2F` (açık), `#C8A96E` (koyu) | Kai Dept. Golden Frame; açık temada beyaz metin için koyulaştırılmış ton (4.8:1) |
| `.graphite` | `#5A5A5F` / `#AEAEB2` | Nötr |

- Ayarlar → Görünüm → "Vurgu rengi". Uygulama kökünde `.tint(theme.accent)`.
- Kodda başka hiçbir yerde sabit vurgu rengi yazılmaz; hep `Theme.accent` / `.tint` kullanılır.
- Diğer tüm renkler semantik: `Color(nsColor: .windowBackgroundColor)`, `.controlBackgroundColor`,
  `.separatorColor`, `.labelColor`, `.secondaryLabelColor`. **Açık ve koyu mod otomatik çalışmalı.**
- Durum renkleri: başarı `.green`, uyarı `.orange`, hata `.red` — her zaman metin + SF Symbol ile birlikte (renk tek başına anlam taşımaz).

## Tipografi
| Kullanım | SwiftUI |
|---|---|
| Sayfa başlığı | `.title2.weight(.bold)` (22 pt) |
| Sayfa alt başlığı | `.body` + `.secondary` |
| Kart başlığı (KAYNAK, HEDEFLER) | `.caption.weight(.semibold)` + `.secondary`, BÜYÜK HARF |
| Gövde | `.body` (13 pt) |
| Yol, klasör, hash, dosya adı | `.system(.caption, design: .monospaced)` (SF Mono) |

Harici font paketlenmez.

## Pencere ve yerleşim
```
┌──────────────┬───────────────────────────────────────────────┐
│ ARAÇLAR      │  Başlık (title2 bold)                          │
│ ▸ Kart Yedekle│  alt başlık (secondary)                       │
│   Dönüştür   │  ┌──── KAYNAK ────┐ ┌──── HEDEFLER ────┐       │
│   Teslim K.  │  │                │ │                  │       │
│   Proje Kur  │  └────────────────┘ └──────────────────┘       │
│   Yeniden A. │  ┌──── Ayarlar (3 sütun) ─────────────────┐    │
│   Altyazı    │  └────────────────────────────────────────┘    │
│              │  ┌──── İlerleme / Sonuç paneli ───────────┐    │
│ v0.1 · FFmpeg│  └────────────────────────────────────────┘    │
│   hazır      │                       [İptal] [Birincil eylem] │
└──────────────┴───────────────────────────────────────────────┘
```
- `NavigationSplitView`, kenar çubuğu 220 pt, `.listStyle(.sidebar)`. Birleşik başlık çubuğu (`.unified`).
- Pencere en az 1000×680. İçerik dolgusu 28 üst/alt, 32 yan. Bölümler arası 20.
- Kenar çubuğu altbilgisi: sürüm + FFmpeg durumu ("FFmpeg hazır" / "FFmpeg yok").
- Birincil eylem sağ altta, `.borderedProminent`, Return kısayolu. İptal solunda, Esc kısayolu.

## Bileşenler (`Sources/KaiToolkit/UI/`)
- **SectionCard(title:)** — 10 pt köşe, 1 pt `separatorColor` çerçeve, 16 pt dolgu, başlık caption-semibold.
- **DropZone** — kesikli çerçeve; sürüklerken `accent` çerçeve + %8 dolgu. Tıklayınca açma paneli. VoiceOver etiketi.
- **VolumeRow** — disk simgesi (`externaldrive` / harici için `externaldrive.fill`), birim adı (yol değil, yol tooltip'te),
  sağda "x GB boş", kaldır düğmesi (`xmark.circle.fill`, `accessibilityLabel("Kaldır")`).
- **ProgressPanel** — başlık + sağda "118,2 / 183,4 GB · 612 MB/s · ~2 dk kaldı", 8 pt ilerleme çubuğu (accent),
  monospaced mevcut dosya satırı, rozet satırı.
- **StatusBadge(kind:text:)** — kapsül, %15 renk zemini; `.ok .warn .fail .neutral`; başında SF Symbol.
- **PageHeader(tool:)** — başlık + alt başlık.

## Ekranlar ve durumlar
Her araç şu durumları açıkça gösterir: **boş → hazır → çalışıyor → bitti (başarılı) → bitti (sorunlu) → hata**.

**Kart Yedekle** (artboard A'nın birebir karşılığı)
- Kaynak seçilince arka planda `OffloadEngine.scan` → kartta "212 dosya · 183,4 GB" gösterilir; birim adı ve
  mümkünse kamera ipucu (klasör yapısından: `PRIVATE/M4ROOT` → Sony, `DCIM` → genel). Tahmin yanlışsa gösterme.
- Hedef kartında her hedefin boş alanı; yetmeyen hedef kırmızı rozetle ("Yetersiz alan") ve başlat düğmesi pasif.
- Ayar satırı 3 sütun: Proje, Kart etiketi, Klasör önizlemesi (monospaced, salt okunur).
- Çalışırken: ProgressPanel + "N doğrulandı" (yeşil) ve "N sorun" (nötr/kırmızı) rozetleri. Girdiler kilitli.
- Bitti: büyük sonuç satırı — ✓ "GÜVENLİ — kart formatlanabilir" ya da ✗ "N dosyada sorun — FORMATLAMA";
  "Raporu aç", "Finder'da göster", "Yeni kart" düğmeleri. Bildirim gönderilir.

**Dönüştür** — üstte DropZone, altında `Table`: Dosya · Format · Motor rozeti (Apple/FFmpeg) · Durum (ilerleme/Göster/Hata).
Ayar seçici sağ üstte `Picker(.menu)`. FFmpeg gerekiyorsa sarı bilgi şeridi + "FFmpeg'i indir" (indirme ilerlemesiyle).

**Teslim Kontrol** — solda DropZone/dosya kartı (codec, çözünürlük, süre özeti), sağda şartname seçici;
altta sonuç rozeti + `Table` (Kontrol · Beklenen · Dosya · Sonuç). Loudness ölçülürken ilerleme.

**Proje Kur / Yeniden Adlandır / Altyazı** — aynı iskelet: ayar SectionCard'ı + önizleme SectionCard'ı + sağ altta birincil eylem.

## Erişilebilirlik ve klavye
- ⌘1…⌘6 araçlar arası geçiş (`Tool` sırası). ⌘O: aktif aracın ana "seç" eylemi.
- Simge-tek düğmelerde `accessibilityLabel`. Metin kontrastı ≥ 4.5:1 (sistem renkleri bunu sağlar).
- Uzun işler sırasında pencere kapatılırsa onay iste ("Yedekleme sürüyor, iptal edilsin mi?").

## Veri modeli eklemeleri
- `AppSettings.accent: AppAccent` (`@AppStorage("appearance.accent")`).
- `OffloadModel.scanSummary: (fileCount: Int, bytes: Int64)?` — kaynak seçilince doldurulur.
- (İsteğe bağlı, UI-8) `RecentJobs`: son 20 işin özeti JSON olarak Application Support'ta.
