# Üçüncü taraf yazılımlar

Kai Toolkit paketinde üçüncü taraf ikili dosya **yoktur**. Aşağıdakiler yalnızca kullanıcı istediğinde
doğrudan üreticisinden indirilir ve Kai Toolkit'in MIT lisansı altında yeniden lisanslanmaz.

| Yazılım | Kaynak | Lisans | Ne zaman |
|---|---|---|---|
| FFmpeg / ffprobe 9.0 (Apple Silicon) | https://www.osxexperts.net/ — kaynak: https://github.com/FFmpeg/FFmpeg | GPL-2.0-or-later | Apple motorunun yapamadığı dönüşümde, kullanıcı onayıyla |
| Whisper modelleri (planlanan) | https://huggingface.co/argmaxinc/whisperkit-coreml | MIT | Altyazı ilk kullanımda |

İndirme adresleri ve SHA-256 değerleri: `Sources/KaiCore/Tools/ToolManifest.swift`.
FFmpeg indirme yöntemi Nashi (orkunisitmak/nashi-app, MIT) projesindeki yaklaşımdan uyarlanmıştır.

Planlanan kaynak bağımlılığı: argmax-oss-swift (WhisperKit), MIT — https://github.com/argmaxinc/argmax-oss-swift
