# Mimari

```
KaiToolkit (SwiftUI app)
 ├─ MediaKit     AVFoundation: MediaProbe, LoudnessReader, AppleTranscoder
 ├─ OffloadKit   FileCopier (tek okuma → N hedef, xxHash64, geri okuma), OffloadEngine
 ├─ ToolsKit     ToolLocator, ToolInstaller (indir + SHA-256 + ditto), FFmpegRunner
 ├─ SubtitleKit  Transcriber protokolü (+ WhisperKit, TASK-S1)
 └─ KaiCore      SAF Swift — Foundation dışında hiçbir şey import etmez
      Hashing/XXH64         akış destekli xxHash64
      Audio/Loudness        BS.1770-4 K-ağırlık + kapılama
      Delivery/*            MediaInfo, DeliverySpec, DeliveryChecker
      Transcode/*           TranscodePreset, EngineSelector, OutputNaming, FFmpegCommand, FFmpegProgressParser
      Offload/*             OffloadSettings/Report/Filter/Planner, MHLWriter
      Project/*, Rename/*   şablon ve adlandırma planları
      Subtitle/*            SubtitleDocument → SRT/VTT
      Tools/ToolManifest    sabitlenmiş indirme URL + SHA-256
      Util/*                TokenRenderer, FileNameSanitizer, Timecode, ByteFormat
```

## Kurallar
- **KaiCore saf kalır.** Karar veren her mantık (hangi motor, çıktı adı, kural sonucu, klasör planı) burada ve testli.
  Platform modülleri yalnızca "uygular". CI'da KaiCore Linux'ta da derlenip test edilir (`Package.swift`, `#if os(macOS)`).
- Uzun işler `Task` içinde, iptal edilebilir (`Task.checkCancellation`). UI modelleri `@MainActor`.
- Dosya kopyalama/okuma 8 MB parçalarla; `F_NOCACHE` ile önbellek atlanır (doğrulama gerçekten diskten okur).
- Harici süreç (ffmpeg) shell'siz çalışır: argümanlar ayrı ayrı `argv`. Kullanıcı verisi asla shell'e gitmez.
- Swift 5 dil modu. Yeni bağımlılık eklemek için önce sor (tek planlı istisna: argmax-oss-swift, TASK-S1).

## Veri akışları
**Offload:** `OffloadEngine.run` → `scan` (filtre) → boş alan kontrolü → dosya başına `FileCopier.copy`
→ `OffloadReport` → hedeflere txt/csv/mhl.

**Dönüştür:** kullanıcı ayarı + girdi uzantısı → `EngineSelector.decide` →
`AppleTranscoder.export` (AVAssetExportSession) ya da `FFmpegRunner.run` (`-progress pipe:1` → `FFmpegProgressParser`).

**Teslim:** `MediaProbe.probe` → (gerekirse) `LoudnessReader.measure` → `DeliveryChecker.check` → tablo.

## Dağıtım
`scripts/bundle.sh`: universal release derleme → `.app` → ad-hoc imza → zip. `scripts/make-dmg.sh`: DMG.
`.github/workflows/build.yml`: macOS 15'te test + paket + artifact; `v*` etiketinde GitHub Release.
Notarization yok (ilk açılışta macOS onay ister: Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç).
