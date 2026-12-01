# Kai Toolkit — Ürün tanımı (v0.1)

Prodüksiyon ekipleri için yerel, açık kaynak macOS araç kutusu. Set, kurgu ve teslim arasındaki
tekrar eden işleri tek uygulamada toplar. İnternet gerektirmez (FFmpeg ve Whisper modeli isteğe bağlı indirme hariç).

- **Platform:** macOS 14+, Apple Silicon ve Intel (universal). FFmpeg indirmesi yalnızca Apple Silicon.
- **Lisans:** MIT. FFmpeg (GPL) uygulamaya gömülmez; kullanıcı isterse üreticiden indirilir, SHA-256 doğrulanır.
- **Dil:** Arayüz Türkçe (v0.1). İngilizce yerelleştirme TASK-L1.
- **Kimin için:** Kai Dept. ekibi, set asistanları, DIT'ler, tek kişilik video üreticiler.

## Araçlar

### 1. Kart Yedekle (offload) — öncelik 1
Kamera kartını bir veya birden çok diske **doğrulayarak** kopyalar; "kart formatlanabilir" kararını verir.

- Kaynak: kart ya da klasör. Hedef: 1+ disk/klasör.
- Hedef alt klasör deseni: `{date:yyyyMMdd}_{project}/{card}` (Ayarlar'dan değişir).
- Kaynak **bir kez** okunur, tüm hedeflere aynı anda yazılır; okurken xxHash64 hesaplanır.
- Hedefe önce `*.kaipart` yazılır; doğrulanınca gerçek ada taşınır. Yarım kopya asla tamam görünmez.
- Doğrulama (varsayılan açık): hedef dosya **önbelleksiz** geri okunur, hash karşılaştırılır.
- Sistem dosyaları atlanır: `.DS_Store`, `._*`, `.Spotlight-V100`, `.Trashes`, `.fseventsd`…
- Başlamadan önce: hedef kaynağın içinde mi, her hedefte %2 paylı boş alan var mı.
- Çıktı (her hedefe): `KaiOffload_<kart>_<zaman>.txt` özet, `.csv` dosya listesi, `ascmhl/000N_….mhl`.
- Sonuç: **GÜVENLİ — kart formatlanabilir** ya da **N dosyada sorun — FORMATLAMA**. macOS bildirimi.
- İptal edilebilir; iptalde `.kaipart` dosyaları silinir.

### 2. Dönüştür (HandBrake alternatifi) — öncelik 1
Sürükle-bırak kuyruk, hazır ayarlar, hibrit motor.

| Ayar | Apple motoru | FFmpeg |
|---|---|---|
| H.264 · Web / sosyal (≤1080p) | ✓ | ✓ libx264 CRF 20 |
| H.264 · Yüksek kalite | ✓ | ✓ CRF 16 |
| HEVC · Küçük dosya | ✓ | ✓ VideoToolbox |
| ProRes 422 | ✓ | ✓ prores_ks |
| ProRes 422 HQ / Proxy | — | ✓ |
| WAV 48k 24-bit, MP3 320k | — | ✓ |
| AAC (M4A) | ✓ | ✓ |
| GIF (paletli) | — | ✓ |
| MP4'e çevir (yeniden kodlamadan) | — | ✓ `-c copy` |

- **Motor seçimi (Otomatik):** ayar Apple'da varsa ve girdi Apple'ın okuyabildiği bir formatsa (MOV, MP4, M4A, WAV…) Apple; değilse FFmpeg.
  FFmpeg gerekiyor ama kurulu değilse "FFmpeg'i indir" kartı çıkar. Ayarlardan "Mümkünse FFmpeg" / "Yalnızca Apple" seçilebilir.
- Çıktı kaynağın yanına `ad_<sonek>.<uzantı>`; çakışmada `(2)`, `(3)`. **Kaynak asla ezilmez.**
- Sıralı işler; dosya başına ilerleme, motor rozeti, hata ayrıntısı, kuyruk bitince bildirim.

### 3. Teslim Kontrol — öncelik 1
Export'u şartnameyle karşılaştırır: **Uygun / Uyarılarla uygun / Uygun değil**.

- Kontroller: kapsayıcı, video codec, çözünürlük (döndürme uygulanmış), kare hızı (29.97 ↔ 30000/1001 eşleşir),
  video bit hızı, ses codec, örnekleme hızı, kanal sayısı, **entegre loudness (BS.1770-4, LUFS)**, tepe seviyesi, süre, dosya boyutu.
- Hazır şablonlar: YouTube 1080p, YouTube 4K, Instagram Reels/TikTok 9:16, Yayın EBU R128, Müşteri master ProRes HQ.
  Platform ses kuralları **uyarı** (platform zaten normalize ediyor), yayın kuralları **hata** üretir.
- Şablonlar başlangıç değeridir; kullanıcı şablonları JSON olarak eklenecek (TASK-D2).
- Loudness ölçümü dosya uzunluğu kadar sürebilir → ilerleme çubuğu.

### 4. Proje Kur
Müşteri + proje + tarih → standart klasör ağacı tek tıkla.
- Şablonlar: "Kai Dept. — Standart prodüksiyon", "Sosyal medya içerik". Özel şablonlar `.kaitemplate` JSON (TASK-P1).
- Türkçe karakterler varsayılan ASCII'ye çevrilir (Ayarlar). Var olan klasörün üzerine yazılmaz.

### 5. Yeniden Adlandır
Desen + belirteçlerle toplu adlandırma, **önce önizleme**.
- Belirteçler: `{project} {scene} {take} {cam} {original} {date:yyyyMMdd} {counter:3}`. Uzantı korunur.
- Çakışmalar (planda aynı ad, klasörde mevcut ad, boş ad) işaretlenir; çakışma varken uygulanmaz.
- İki aşamalı uygulama (A↔B takası güvenli). Her klasöre `.kai-rename-undo.csv` geri alma kaydı.

### 6. Altyazı
Video/ses → SRT (ve VTT), tamamen cihazda.
- Motor: WhisperKit (argmax-oss-swift, MIT) — TASK-S1. Model ilk kullanımda indirilir.
- Dil: Türkçe / İngilizce / otomatik. Satır ≤ 42 karakter, en fazla 2 satır, çakışan zamanlar düzeltilir.

## Değişmez kurallar
1. Kaynak dosyalar asla değiştirilmez ya da ezilmez (yeniden adlandırma hariç; o da onaylı ve geri alınabilir).
2. Hiçbir doğrulanmamış kopya "tamam" gösterilmez.
3. İnternet yalnızca kullanıcı bir indirme başlattığında kullanılır.
4. Üçüncü taraf ikili dosyalar uygulamayla dağıtılmaz.
