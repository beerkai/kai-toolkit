# Sonraki araç fikirleri

v0.1'den sonra değerlendirilecek. Hepsi mevcut çekirdeği (xxHash, FFmpeg, MediaProbe) yeniden kullanır.

| Araç | Ne yapar | Neden ucuz |
|---|---|---|
| **Yedek Doğrula** | Bir diskteki yedeği MHL'e ya da başka bir diske karşı yeniden hash'ler ("arşiv hâlâ sağlam mı?") | XXH64 + MHL zaten var |
| **Proxy + Contact Sheet** | Footage klasöründen ProRes Proxy ve kare özet PDF'i (çekim adı, süre, TC) | FFmpeg ayarı + kare yakalama |
| **LUT Uygula** | `.cube` LUT önizle ve toplu uygula (müşteri önizlemesi için) | FFmpeg `lut3d` |
| **Metadata Temizle** | Teslimden önce GPS, cihaz, kişisel metadata'yı sil | FFmpeg `-map_metadata -1` |
| **Disk Hız Testi** | Sette takılan diskin gerçek yazma/okuma hızı (offload süresi tahmini) | FileCopier altyapısı |
| **Teslim Paketi** | Export + altyazı + thumbnail + QC raporu → müşteri klasörü/zip | Mevcut araçların birleşimi |
| **Kare Yakala** | Videodan timecode'lu still (PNG/JPG), sosyal medya kapakları | AVAssetImageGenerator |
