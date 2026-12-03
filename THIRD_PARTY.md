# Üçüncü taraf yazılımlar

Kai Toolkit paketinde üçüncü taraf ikili dosya **yoktur**. Aşağıdakiler yalnızca kullanıcı istediğinde
doğrudan üreticisinden indirilir ve Kai Toolkit'in MIT lisansı altında yeniden lisanslanmaz.

| Yazılım | Kaynak | Lisans | Ne zaman |
|---|---|---|---|
| FFmpeg / ffprobe 9.1 (Apple Silicon) | https://www.osxexperts.net/ — kaynak: https://github.com/FFmpeg/FFmpeg | GPL-2.0-or-later | Apple motorunun yapamadığı dönüşümde, kullanıcı onayıyla |
| Whisper modelleri | https://huggingface.co/argmaxinc/whisperkit-coreml | MIT | Altyazı ilk kullanımda |
| LibreOffice 26.8.3 | https://download.documentfoundation.org/libreoffice/stable/26.8.3/ | MPL-2.0 | Hesap tablosu, sunum ve yüksek kaliteli belge PDF'i; kullanıcı onayıyla |

İndirme adresleri ve SHA-256 değerleri: `Sources/KaiCore/Tools/ToolManifest.swift`.
FFmpeg indirme yöntemi Nashi (orkunisitmak/nashi-app, MIT) projesindeki yaklaşımdan uyarlanmıştır.

Kaynak bağımlılığı (yalnızca macOS hedefi): argmax-oss-swift 1.0 (WhisperKit), MIT — https://github.com/argmaxinc/argmax-oss-swift
