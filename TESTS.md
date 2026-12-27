# Sosy Edit AI · doğrulama kayıtları

[Özellik tablosu](FEATURES.md) · [Kaynak ağacı](https://github.com/sosy-mixer/mixer/tree/421cd1ac2103b4a8624e1a28912b30f576723e02)

Uygulama, simülatör, bilgisayar ve fiziksel iPhone sonuçları ayrı değerlendirilir. Ölçümlerde kişisel medya yok. Sinyaller, test desenleri ve sahne ölçümleri test sırasında üretilir. Tek bir test satırı birden çok özelliği, bir özellik de birden çok test grubunu kapsayabilir.

## Zaman çizelgesi, ses ve kurgu

[Swift ve C++ işi](https://github.com/sosy-mixer/mixer/actions/runs/52165338530/job/161307602677) · 421cd1ac21. Çıktının PASS satırları aşağıda. İlgili komut `bash ci.sh tests`. `RUNNER_TEMP` yazılabilir geçici bir dizin olmalı.

Bu işte tüm Swift dosyaları ayrıştırılıyor. Apple arayüzleri ve kodlayıcıları Linux'ta derlenmiyor. [Özellik testleri](Tests/FeatureChecks.swift), [regresyonlar](Tests/Regression.swift), [zamanlama](Tests/CheckTiming.swift), [kurgu](Tests/CheckCuration.swift), [model](Tests/TestSuite.swift) ve [C++](Tests/Metrics.cpp) gerçek işlem kodunu çağırıyor. Referans profili için ölçüm dizileri oluşturuluyor. Örneğin bir kutunun hareketinden metin animasyonu tahmini denetleniyor. Bu deney Vision'ın gerçek videolardaki tanıma başarısını ölçmüyor.

```text
PASS manual override reporting, cross-variant lock, unlock and overlap rejection
PASS blanks, cards, freeze cadence, cuts, manual rejects, deduplication, speech cues, hook, locks, replacement and no filler
PASS measured candidates from 720 decoded fixture samples, no file paths in model context
PASS three Qwen proposals round-trip, manual approval, V1 pin and A1 protection, real drop keyframes
PASS malformed, unrelated and out-of-range model operations rejected
PASS all 90 reverse samples inside trim, linked picture/audio split, freeze, ripple, retime, copy and lock rejection
PASS beat remapping, 120 subtitle replacements without leaking tracks and protection of locked text
PASS timed Director captions, pinned-line preservation, two-source match handles and visual-only command scope
PASS four five-knot curves, identity, monotone segments, animated control points and project persistence
PASS 48 kHz stereo, 16 onsets, 120.0 BPM, 2 drops, EQ, dynamics and nonzero synchronized retime
PASS rejected invalid project ranges and unsafe paths
PASS project list, rename and folder, automatic revision, favorite, cache byte count and purge without modifying source
PASS stacked visual, audio and grading layers, PiP, snap, group movement, replace, velocity, all animated motion and FX keys, easing and two subtitle tracks
PASS cached 120 time-stamped measurements, sharpness, zoom, shake, color, text motion and beat estimates, profile overrides and reference exclusion
PASS 2x pitch test: protected 439 and unprotected 879 cycles, stationary noise change -10.65165637204959 dB, active probe power ratio 0.9804791019508567
PASS 12 trim isolation cases: reverse, variable speeds and pitch protection
PASS VFR constant pan at 120 frame positions, cut and flash boundaries, corrected jitter ratio 0.0010478514354444195
PASS 16 canvas, fit and crop combinations, stabilized feature projection and matte coverage
PASS smart 9:16 crop kept 41 supplied focus coordinates centred
PASS beat shake scoped to 2 selected drops in 10 marks, missing drops and invalid magnitudes rejected
PASS all 10 template suggestions applied, emotional opening and intensity order on test footage
PASS integer timeline: split, Bezier continuity, ripple, roll, slip, slide, reorder, group, lock, reverse, hold, extract, canvas and FPS
PASS word timings, SRT, 10 templates x 3 variants, exact Turkish command, drop actions, scoped revision and locked item
PASS local archives, undo deletion, manual checkpoint, clone, streaming media package and truncated-package rejection
PASS reference 360/360, 960 source frames, motion curves, beat placement, flash spacing, three independent edits
PASS BGRA exposure, duplicate, pan, flash and cut
```

## Her kareyi sayma

Linux'ta FFmpeg ile oluşturulan kayıpsız H.264 filmler çözüldü. Kareler küçük sentetik test desenleridir. [30 saniye ve 60 fps](Tests/AllFrames.py) ile [değişken zaman damgası](Tests/VariableRate.py) testleri FrameCore ölçümlerini denetler. Aynı uzunluktaki bir iPhone videosunun analiz süresi veya tüm Apple Vision zinciri bu testten çıkarılamaz.

```text
Tests/VariableRate.py · exit 0
VFR 207 207 max timestamp delta 0.0003333333333337407
PASS 207/207 VFR frames, cut #60, one flash #105 and no false cut on return.

Tests/AllFrames.py · exit 0
PASS: real FrameCore.h invoked on 1800/1800 decoded test frames. Flash at zero-based 771 only. Only cuts at 700 and 1301. No false cut at 772.
```

[Mac üzerinde AVAssetReader](https://github.com/sosy-mixer/mixer/actions/runs/52152487349/job/161266414469) · 6ca7c06. Erken sürümdeki [değişken zamanlı film](Tests/CheckFrames.swift) kontrolü. Sonradan eklenen SwiftUI ekranlarını ve MP4 çıkışını bu koşu doğrulamaz.

```text
Xcode 26.6
PASS 207/207 display frames, exact variable timestamps, holds, cut and one-frame flash.
```

## iOS paketi

İmzalanmamış iPhone arm64 paketi · iOS 26 ve üzeri · **1.0 (6)** · [kaynak 421cd1ac2](https://github.com/sosy-mixer/mixer/tree/421cd1ac2103b4a8624e1a28912b30f576723e02)

[Expo derlemesini aç](https://expo.dev/accounts/sosy11s-team/projects/sosy/workflows/01a2b924-4095-7205-b166-d384a73f3f91#job-01a2b924-42c4-7f0d-b975-c749d87fe4db) → **Artifacts** → **SosyEditAI** → **SosyEditAI.ipa**. Expo bağlantısı takım oturumu gerektirebilir. Expo’nun GitHub'a bildirdiği sonuç `Job has succeeded.` (2026-12-27 20:17:26 UTC).

Bu iş [paketleme komutunu](https://github.com/sosy-mixer/mixer/blob/421cd1ac2103b4a8624e1a28912b30f576723e02/build.sh) çalıştırır. Ana uygulama ve Pulse uzantısının mimarisi, plist dosyaları, çalıştırılabilir adları, alt sistem sürümü ve ZIP bütünlüğü denetlenir. [İş akışında](https://github.com/sosy-mixer/mixer/blob/421cd1ac2103b4a8624e1a28912b30f576723e02/.eas/workflows/sosyedit.yml) boş paket kabul edilmez. Son adım IPA dosyasının yüklenmesidir.

Ekran videosu veya özel medya paylaşılmadı. iPhone'a kurmak için geçerli bir profille ana uygulamayı ve içindeki **PlugIns/Pulse.appex** uzantısını ve **Frameworks/llama.framework** kitaplığını imzala. Bu pakette Apple dağıtım imzası yok. Fiziksel cihazda kurulum, akıcılık ve işlevlerin tamamı doğrulanmadı.



## İndirilen model ve seçeneklerin denetimi

### [Cihaz içi kurgu motoru · Qwen3 4B](https://github.com/sosy-mixer/mixer/actions/runs/52164170876/job/161303812977)

Linux x64, geçici GitHub işçisi · 3107da7d4d. Swift ile C++ köprüsü gerçek GGUF dosyasını CPU üzerinde açtı. Model ağırlıklarının ve llama.cpp sürümünün SHA-256 özetleri doğrulandı. [Test sürücüsü](Tests/RealModel.swift) video görüntülerinin yerine ölçüm dizisi gönderdi. Bu deney modelin iPhone performansını veya videoları nasıl anladığını ölçmez.

İstek, drop geldiğinde zoom ve flaş kullanılan hızlı bir anime kurgusuydu. Ölçüm tablosundan gelen ham seçeneklerde sahne numaraları 0'dan başlar. Kullanılan gerçek zaman çizelgesi, eldeki çekim ve müzik süreleriyle sınırlıdır.

| Plan | Önerilen sahneler | Hız | Efekt | Zaman | Geçiş | Renk | Hareket |
|---|---|---:|---|---|---|---|---|
| 1 | 0, 1, 2, 4, 5 | %125 | zoomFlash · %90 | drop | cut | vivid | push |
| 2 | 1, 3, 5, 4, 2 | %150 | zoomFlash · %85 | drop | flash | style | tilt |
| 3 | 4, 5, 0, 1, 2 | %100 | zoomFlash · %55 | drop | cut | dark | pull |

Revizyon isteği “Sarsıntıyı kaldır” idi. Model cevabı aşağıda.

```json
[{"op":"remove","key":"shake","value":0}]
```

```text
PASS local GGUF model produced three structured responses with in-range scene IDs
PASS real Qwen3 4B inferred from measured source data and committed three valid video timelines with independent A1
PASS local inference engine, Turkish revision removed shake only
PASS rejected unrelated color operation before application
PASS cancelled local model before opening the file
```

Bu denetimde programlanan cevaba dönüş kapalı. [Regresyon testi](Tests/ModelChecks.swift) düzenleme motoruna kaydedilmiş bir model çıktısı verir. [Gerçek model deneyi](Tests/realmodel.sh) ise ağırlıkları indirip yeni yanıt üretir. Komutun dışında doygunluk değişikliği isteyen sonuç reddedildi. Aynı iş akışında ilk sürümdeki test bir eğim hareketi için ölçek anahtarı aramıştı. Beklenti rotasyon olarak düzeltildi ve sonraki Swift testleri geçti.

## Apple ortamındaki denetimler

### [Önceki yapıda MP4 ve piksel ölçümü · simülatör adımı zaman aşımına uğradı](https://github.com/sosy-mixer/mixer/actions/runs/52160370606/job/161291639181)

```text
Xcode 26.6
Build version 17F113
IPA SHA-256 86d075efd5018e0810533602a50443abe919c2be0b7a21654ab4b8feb245b33d
PASS pixel response for transform keys, 10 transitions, 15 FX, enhancement, color, cube, masks, 9 blend modes, Core Text and timed highlights
PASS decoded adjacent frames, measured blend and reverse seek
PASS PCM import: 8 onsets • 8 bass peaks • 120.0 BPM
PASS 120 frames, 3 proposals, 2 selected clips
PASS restored portable project, preview pixels changed, PiP, text, grade and audio
PASS MP4 720x1280 30.0fps H.264 frames=33 duration=1.1 audio=AAC signal present kbps=37.95833203125
PASS cancellation at the video stage, removal of partial MP4 and reload of stored edit
PASS decoded H.264 1080x1920 24.0 fps, 8 frames, 10 Mb/s requested, monotonic progress and decoded AAC
PASS decoded H.264 720x1280 25.0 fps, 8 frames, 6 Mb/s requested, monotonic progress and decoded AAC
PASS decoded H.264 720x1280 60.0 fps, 20 frames, 9 Mb/s requested, monotonic progress and decoded AAC
PASS decoded HEVC 1080x1920 30.0 fps, 10 frames, 7 Mb/s requested, monotonic progress and decoded AAC
PASS decoded H.264 2160x3840 30.0 fps, 10 frames, 26 Mb/s requested, monotonic progress and decoded AAC
```


## Cihaz kabulü

- Gerçek iPhone üzerinde ESign imzası, ilk açılış, Fotoğraflar ve Dosyalar seçimleri, arka plana geçiş ve proje kurtarma.
- Uzun kayıt, VFR, HEVC, dikey döndürme, donanım hızlandırma, arka plan maskesi ve izinli konuşma modelleri.
- Sistem izinlerinin reddi, ayrı uygulama uzantısının imzası, Dynamic Island, ısı, bellek ve ProMotion ölçümü.
- Kullanıcının seçtiği gerçek klip ve müzikle algısal kalite, ses-görüntü uyumu ve stil değerlendirmesi.

Bu maddeler fiziksel cihaz testi gerektirir. Cihazda 120 FPS, her içerikte kusursuz model sonucu veya tüm 210 maddenin kabulü iddia edilmiyor.
