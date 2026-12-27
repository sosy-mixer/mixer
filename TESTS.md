# Sosy Edit AI · doğrulama kayıtları

[Özellik tablosu](FEATURES.md) · [Kaynak ağacı](https://github.com/sosy-mixer/mixer/tree/3dacbfbfbddc46e7dd6d44d020433c704a51e78d)

Uygulama, simülatör, bilgisayar ve fiziksel iPhone sonuçları ayrı değerlendirilir. Ölçümlerde kişisel medya yok. Sinyaller, test desenleri ve sahne ölçümleri test sırasında üretilir. Tek bir test satırı birden çok özelliği, bir özellik de birden çok test grubunu kapsayabilir.

## Zaman çizelgesi, ses ve kurgu

[Swift ve C++ işi](https://github.com/sosy-mixer/mixer/actions/runs/52159451026/job/161288694538) · 3dacbfbfbd. Çıktının PASS satırları aşağıda. İlgili komut `bash ci.sh tests`. `RUNNER_TEMP` yazılabilir geçici bir dizin olmalı.

Bu işte tüm Swift dosyaları ayrıştırılıyor. Apple arayüzleri ve kodlayıcıları Linux'ta derlenmiyor. [Özellik testleri](Tests/FeatureChecks.swift), [regresyonlar](Tests/Regression.swift), [zamanlama](Tests/CheckTiming.swift), [kurgu](Tests/CheckCuration.swift), [model](Tests/TestSuite.swift) ve [C++](Tests/Metrics.cpp) gerçek işlem kodunu çağırıyor. Referans profili için ölçüm dizileri oluşturuluyor. Örneğin bir kutunun hareketinden metin animasyonu tahmini denetleniyor. Bu deney Vision'ın gerçek videolardaki tanıma başarısını ölçmüyor.

```text
PASS manual override reporting, cross-variant lock, unlock and overlap rejection
PASS blanks, cards, freeze cadence, cuts, manual rejects, deduplication, speech cues, hook, locks, replacement and no filler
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

## Kesim ve kamera hareketi

- Ses deneyinde seçilen bölüm sessiz bırakıldı, iki yanına 0,85 genlikte sinyal eklendi. 8, 15 ve 26 karelik çıktılarda düz ve ters yönde, perde düzeltmesi açık ve kapalı olarak 12 kombinasyonun iki kanalındaki her örnek sıfır kaldı.
- [Kamera izi](MotionStudy.swift) için değişken aralıklı 120 konumda doğrusal pan ve ani sahne değişimi denendi. Hareket düzeltmesinin mutlak sapması her eksende 0,00000001'in altında kaldı. Tekrarlı dikey titreşim deneyinde kalan hareketin başlangıç hareketine oranı yaklaşık 0,00105 oldu. Bunlar girdi vektörleri bilinen kontrollü deneyler. Bir kamerayla çekilmiş videodaki performansı göstermezler.
- Dört en-boy oranı, iki ölçekleme seçeneği ve iki kırpma ölçüsüyle 16 kombinasyonda kadrajın kenarları ve izlenen koordinatın yeri kontrol edildi. Piksel ve Vision testi ayrıca değerlendirilir.

## Cihaz kabulü

- Gerçek iPhone üzerinde ESign imzası, ilk açılış, Fotoğraflar ve Dosyalar seçimleri, arka plana geçiş ve proje kurtarma.
- Uzun kayıt, VFR, HEVC, dikey döndürme, donanım hızlandırma, arka plan maskesi ve izinli konuşma modelleri.
- Sistem izinlerinin reddi, ayrı uygulama uzantısının imzası, Dynamic Island, ısı, bellek ve ProMotion ölçümü.
- Kullanıcının seçtiği gerçek klip ve müzikle algısal kalite, ses-görüntü uyumu ve stil değerlendirmesi.

Bu maddeler fiziksel cihaz testi gerektirir. Cihazda 120 FPS, her içerikte kusursuz model sonucu veya tüm 210 maddenin kabulü iddia edilmiyor.
