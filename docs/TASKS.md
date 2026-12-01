# Görevler

Kod derleyicisiz yazıldı. **TASK-00 her şeyden önce gelir.** Her görev = bir commit.

## Temel
- [x] **TASK-00 — CI yeşil.** `swift test` ve `scripts/bundle.sh` macOS 15'te geçsin, Linux `core-linux` işi geçsin.
  Yalnızca derleme hatalarını düzelt; davranış değiştirme. Düzeltilen her noktayı rapora yaz.
- [x] **TASK-01 — Donanımsız test modu.** `scripts/fixtures.sh` (CI'da çalışır): ffmpeg ile kısa test klipleri
  (`testsrc` + 997 Hz sinüs, -23 ve -14 LUFS) ve sahte kart klasörü (DCIM/…, `._` ve `.DS_Store` dahil) üretsin.
  OffloadKit için XCTest: geçici klasörde kart → 2 hedef; bir hedefte dosyayı bozup `mismatch` beklesin.

## Kart Yedekle
- [ ] **TASK-O1** — Kart takılınca öneri: `NSWorkspace.didMountNotification` → "Bu kartı yedekle?" (DCIM/PRIVATE/CLIP klasörü varsa).
- [ ] **TASK-O2** — Hedefleri paralel yaz (şu an tek okuma, sıralı yazma). Ölç: 2 SSD'de MB/s.
- [ ] **TASK-O3** — Kaldığı yerden devam: hedefte aynı boyut + aynı hash varsa atla.
- [ ] **TASK-O4** — `ascmhl_chain.xml` (C4 hash) ve `ascmhl verify` ile uyumluluk testi (CI'da pip `ascmhl`).
- [ ] **TASK-O5** — Rapor PDF (ekipte paylaşmak için) ve "son yedeklemeler" geçmişi.

## Dönüştür
- [ ] **TASK-C1** — Klasör bırakma (içindeki medya dosyaları), çoklu ayar ("hem web hem proxy").
- [x] **TASK-C2** — Çıktı klasörü seçimi. Varsayılan son seçilen; yoksa kaynağın yanında Donusturulen. Çakışmada ` (1)`.
- [x] **TASK-C5** — Dönüştürme kataloğu: tür algılama, hedef biçimler, klasör politikası, ` (1)` çakışması, görsel boyut. KaiCore, Linux.
- [ ] **TASK-C3** — macOS 15+ için `AVAssetExportSession.export(to:as:)` ve `states(updateInterval:)` (ilerleme).
- [ ] **TASK-C4** — Özel ayar editörü (çözünürlük, CRF, bit hızı) → JSON olarak sakla.
- [x] **TASK-T1** — `ToolManifest` URL ve SHA-256'larını upstream'de yayınlanan değerlerle doğrula; indirme ilerlemesi göster.
- [x] **TASK-T2** — LibreOffice 26.8.3 DMG, resmi adres ve SHA-256. Repoya girmez; kullanıcı onayıyla Application Support'a kurulur.

## Teslim Kontrol
- [ ] **TASK-D1** — Toplu kontrol: klasör bırak, her dosya bir satır.
- [ ] **TASK-D2** — Kullanıcı şablonları (JSON içe/dışa aktar, `.kaispec`).
- [ ] **TASK-D3** — True peak (4× oversampling, BS.1770-4 Ek 2) ve LRA.
- [ ] **TASK-D4** — AVFoundation okuyamazsa `ffprobe -show_streams -of json` ile `MediaInfo` doldur (MXF, MKV).
- [ ] **TASK-D5** — Kontrol raporunu PDF/metin olarak dışa aktar (müşteriye "teknik QC" eki).

## Proje / Adlandırma
- [ ] **TASK-P1** — Şablon editörü ve `.kaitemplate` içe/dışa aktarma.
- [ ] **TASK-R1** — Geri al düğmesi (`.kai-rename-undo.csv`'den).
- [ ] **TASK-R2** — Kamera metadata belirteçleri (`{reel}`, `{tc}`) — AVFoundation metadata'dan.

## Altyazı
- [x] **TASK-S1** — `argmax-oss-swift` (from: "1.0.0"), ürün `WhisperKit`. `WhisperTranscriber: Transcriber`.
  Model adlarını https://huggingface.co/argmaxinc/whisperkit-coreml üzerinden doğrula. Model indirme ilerlemesi.
  Not: bağımlılık yalnızca macOS hedefinde (`#if os(macOS)` bloğu).
- [ ] **TASK-S2** — Altyazı düzenleyici (satır düzelt, zaman kaydır) ve VTT dışa aktarma düğmesi.

## Uygulama
- [x] **UI-1 — Tema.** `Theme.swift` + `AppAccent` (sistem / Kai altını / grafit), Ayarlar → Görünüm, kökte `.tint`. Açık/koyu mod.
- [x] **UI-2 — Kenar çubuğu.** Bölüm başlığı, altbilgide sürüm + FFmpeg durumu, ⌘1…⌘6.
- [x] **UI-3 — Ortak bileşenler.** `UI/` altında SectionCard, VolumeRow, ProgressPanel, PageHeader; StatusBadge'e SF Symbol.
- [x] **UI-4 — Kart Yedekle ekranı** artboard A'ya birebir: tarama özeti, yetersiz alan uyarısı, sonuç satırı, "Yeni kart".
- [x] **UI-5 — Dönüştür ekranı:** Table, motor rozeti, FFmpeg indirme şeridi + ilerleme.
- [x] **UI-6 — Teslim Kontrol ekranı:** dosya özet kartı + sonuç tablosu.
- [x] **UI-7 — Proje Kur / Yeniden Adlandır / Altyazı** aynı iskelete.
- [x] **UI-8 — Boş durumlar, hata mesajları, kapanış onayı;** isteğe bağlı son işler listesi.
- [x] **UI-9 — Uygulama ikonu + DMG arka planı** (Swift betiğiyle CI'da üretilir, KaiLabel'daki `make-icon.swift` gibi).
- [x] **UI-10 — Kendi bileşen dili.** Buton, alan, menü, segment ve onay kutusu `UI/` altında; ölçü ve renk `Theme` jetonlarından.
- [x] **UI-11 — Kullanıcı dostu tur.** Adım ipuçları, devre dışı nedeni, onay, bitmiş ekranda hedef ekleme gizli, boyutlar `1,2 GB`.
- [x] **UI-12 — Kuyruktan kaldır.** Bekleyen, biten ve hatalı satır onay olmadan çıkar. Çalışan satır onay ister; süreç durur, yarım çıktı silinir, kaynak kalır.
- [x] **UI-13 — Ayarlar.** ⌘, ve kenar çubuğu. Genel, Yedekleme, Dönüştürme, Araçlar, Görünüm.
- [x] **UI-14 — Her şey dönüştürücü.** Görsel, belge ve karışık kuyruk. WebP yoksa dürüst not.
- [x] **UI-15 — Belgelendirme.** Görsellerden PDF, sayfa görseli, birleştirme, belge ↔ PDF.
- [x] **UI-16 — kai. ikonu.** Kırmızı squircle, krem yazı, koyu nokta. DMG oku ve disk ikonu.
- [x] **UI-17 — Kai kırmızısı.** Varsayılan vurgu #F23A22 / koyu #FF4A30. Hata rengi bordo, yeşil durur.
- [x] **UI-18 — İkon noktası.** Baseline'a oturur, 'i'ye yakın.
- [x] **UI-19 — Kenar çubuğu.** Kai kırmızısında seçim kırmızı; sistem vurgusunda macOS rengi.
- [x] **UI-20 — Dönüştür alt başlığı.** Video, ses, görsel ve belge.
- [x] **UI-21 — Kalan sistem mavisi.** Menü ve tarih alanı da Kai kırmızısını izler.
- [ ] **TASK-L1** — İngilizce yerelleştirme (String Catalog).
- [ ] **TASK-U1** — Güncelleme kontrolü (GitHub Releases, KaiLabel'daki `UpdateProbe` gibi).
