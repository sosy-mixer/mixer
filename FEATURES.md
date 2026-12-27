# Sosy Edit AI · 210 özellik için doğrulama raporu

[İncelenen kaynak](https://github.com/sosy-mixer/mixer/tree/3dacbfbfbddc46e7dd6d44d020433c704a51e78d) · iPhone · iOS 26 ve sonrası

Her satır bir ürün gereksinimi. Bir veri modeli veya işlem testi, ilgili ekranın ve fiziksel iPhone davranışının sınandığı anlamına gelmez. **210 özelliğin tamamının çalıştığı doğrulanmadı.**

| Kaynak durumu | Adet |
|---|---:|
| Uygulandı | 180 |
| Koşullu veya kısmi | 30 |
| Uygulaması bekliyor | 0 |
| Toplam | 210 |

**112** satır için en az bir hedefli test veya bileşen kanıtı var. **98** satırda hedefli doğrulama bekliyor. Test sayısı kaynak durumundan ayrı tutuldu.

- **Uygulandı** ifadesi kaynağın ve çağrıldığı yolun mevcut olduğunu belirtir. Cihaz kabulü ayrıca yapılmalıdır.
- **Kısmi** sınırlı bir uygulamayı, **Koşullu** izin, model veya donanım bağımlılığını gösterir.
- **Bekliyor** test sütununda o gereksinim için yeterli sonuç alınmadığını gösterir. Derleyicinin kabul etmesi tek başına özellik testi sayılmadı.

## Doğrulama kayıtları

- **L** [Swift ve C++ test çıktıları](https://github.com/sosy-mixer/mixer/actions/runs/52159451026). Zaman çizelgesi, proje dosyaları, ses örnekleri ve kurgu planı doğrulandı. Görsel kalite veya etkileşim testi bu grupta yok.
- **F** [1.800 kare](Tests/AllFrames.py), [değişken hız](Tests/VariableRate.py) ve [piksel ölçümleri](Tests/Metrics.cpp). FFmpeg + C++ ile çekirdek algoritmanın sentetik H.264 testi.
- **A** [Apple video okuma testi](https://github.com/sosy-mixer/mixer/actions/runs/52152487349). Xcode 26.6 ve AVAssetReader ile 207 örnek. Cihaz testi yapılmadı.
- [Test kayıtları ve kapsam](TESTS.md). **L** işaretli kurgu ve referans testlerinde yerel örnek sinyaller ve ölçüm dizileri kullanıldı. Bu sonuçlar model doğruluğu ya da cihaz performansı ölçümü değildir.

Fiziksel iPhone, sertifika, Photos izinleri, termal dayanım ve ProMotion için cihaz testi bekliyor.

## 1. Projeler

[Projects.swift](Projects.swift) · [Archive.swift](Archive.swift) · [Studio.swift](Studio.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 1 | Yeni proje | Uygulandı | L | Tuval ve kare hızıyla yerel proje oluşturma |
| 2 | Çoklu arşiv | Uygulandı | L | Proje kartları, arama ve son düzenleme sırası |
| 3 | Otomatik kayıt | Uygulandı | Bekliyor | Değişiklikle birlikte atomik JSON kayıt, kapanışta oynatma konumu |
| 4 | Manuel kayıt noktası | Uygulandı | L | Adlandırılan sürümü diske yazma |
| 5 | Çoğaltma | Uygulandı | L | Yeni kimlik ve özgün dosya kopyaları |
| 6 | Silineni geri alma | Uygulandı | L | Çöp kutusu ve onaylı kalıcı silme |
| 7 | Sürüm geçmişi | Uygulandı | L | 30 otomatik sürüm ve ayrı kayıt noktaları |
| 8 | Yeniden adlandırma | Uygulandı | L | Arşiv ve proje paneli |
| 9 | Klasörler | Uygulandı | L | Tek düzey klasör adıyla gruplama ve filtreleme |
| 10 | Taşınabilir paket | Uygulandı | L | .sosyedit manifesti ve özgün medya. Geçmiş, model ve önbellek dahil edilmez |

## 2. Medya

[MediaIO.swift](MediaIO.swift) · [Operations.swift](Operations.swift) · [MediaPanel.swift](MediaPanel.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 11 | Photos | Uygulandı | Bekliyor | Sistem seçicisi, dosyayı uygulama alanına kopyalama |
| 12 | Files | Uygulandı | Bekliyor | Belge seçicisiyle yerel içe aktarma |
| 13 | Çoklu seçim | Uygulandı | Bekliyor | Photos seçim sırası ve çoklu dosya seçimi |
| 14 | Fotoğraf | Uygulandı | Bekliyor | Yön bilgili hareketsiz kare ve süre değişimi |
| 15 | Yerel ses | Uygulandı | Bekliyor | Ayrı ses katmanı ve kaynak analizi |
| 16 | Videodan ses | Uygulandı | L | Kaynakla bağlı ses katmanı oluşturma, görüntü kanalının sesini kapatma |
| 17 | Yeniden bağlama | Uygulandı | Bekliyor | Kaynağı yeniden kopyalama ve süre uyumluluğunu denetleme |
| 18 | Favoriler | Uygulandı | L | Medya yıldızı ve filtre |
| 19 | Dosya önizlemesi | Uygulandı | Bekliyor | Quick Look ve küçük resimler |
| 20 | Proxy | Uygulandı | Bekliyor | 720p önizleme kopyası, süresini kontrol etme, tam kaynakla dışa aktarma |

## 3. Zaman çizelgesi

[Timeline.swift](Timeline.swift) · [Tracks.swift](Tracks.swift) · [Editor.swift](Editor.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 21 | Çoklu video | Uygulandı | L | Aynı anda görünür görüntü katmanları |
| 22 | Çoklu ses | Uygulandı | L | Zaman hizalı stereo miks |
| 23 | Metin kanalı | Uygulandı | L | Bağımsız düzenlenebilir metin klipleri |
| 24 | Efekt kanalı | Uygulandı | L | Görüntüleri birlikte işleyen ayar katmanı |
| 25 | Yakınlaştırma | Uygulandı | Bekliyor | İki parmak ve büyüteçlerle ölçekleme |
| 26 | Kare hassasiyeti | Uygulandı | L | Tam sayılı kare saatinde tek adımlı gezinme |
| 27 | Sürükleyerek sıralama | Uygulandı | Bekliyor | Seçili klibi aynı kanaldaki klibe bırakınca yeniden sırala |
| 28 | Hizalama | Uygulandı | L | Klip sınırlarına ve vuruşlara piksel toleranslı yakalama |
| 29 | Çoklu seçim | Uygulandı | L | Birden fazla kimliği taşıma ve silme |
| 30 | Katman kilidi | Uygulandı | L | Klip ve kanal değişikliklerini işlemden önce reddetme |

## 4. Kesme

[Timeline.swift](Timeline.swift) · [Trimming.swift](Trimming.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 31 | Böl | Uygulandı | L | Kaynak zamanını, sözcükleri ve eğrileri bölme |
| 32 | Kırp | Uygulandı | L | Başlangıç ve bitiş sınırını kesme |
| 33 | Ripple Delete | Uygulandı | L | Silinen süreyi aynı katmandan kapatma |
| 34 | Ripple Edit | Uygulandı | L | Kısalan sürenin ardından gelen klipleri kaydırma |
| 35 | Roll | Uygulandı | L | Komşu kliplerle ortak sınırı kaydırma |
| 36 | Slip | Uygulandı | L | Zaman çizelgesi sabitken kaynak aralığını kaydırma |
| 37 | Slide | Uygulandı | L | Komşuların uçlarını değiştirerek klibi taşıma |
| 38 | Klip çoğaltma | Uygulandı | L | Ardına bağımsız kopya ekleme |
| 39 | Değiştirme | Uygulandı | L | Kaynağı değiştirip proje süresini koruma |
| 40 | Gruplama | Uygulandı | L | İlişkili klipleri birlikte taşıma |

## 5. Hareket ve anahtar kare

[Model.swift](Model.swift) · [Keys.swift](Keys.swift) · [CanvasFX.swift](CanvasFX.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 41 | Konum | Uygulandı | L | X ve Y parametreleri |
| 42 | Ölçek | Uygulandı | L | Merkez etrafında ölçek |
| 43 | Döndürme | Uygulandı | L | Derece cinsinden açı |
| 44 | Opaklık | Uygulandı | L | Alfa değişimi |
| 45 | Kırpma | Uygulandı | L | Merkez ve boyut anahtarları |
| 46 | Bézier | Uygulandı | L | Kübik ara değerleme ve kırpmada eğriyi bölme |
| 47 | Ease-in | Uygulandı | L | Yavaş başlangıç |
| 48 | Ease-out | Uygulandı | L | Yavaş bitiş |
| 49 | Grafik editörü | Uygulandı | Bekliyor | İki kolu sürükleme, zaman çizgisinde değer grafiği |
| 50 | Anahtar kare kopyalama | Uygulandı | L | Kanalı kopyalama ve hedef aralığına uyarlama |

## 6. Hız ve zaman

[Trimming.swift](Trimming.swift) · [Timeline.swift](Timeline.swift) · [FrameSource.swift](FrameSource.swift) · [SoundDesign.swift](SoundDesign.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 51 | Ağır çekim | Uygulandı | L | Klip süresini uzatma ve sesi eşleme |
| 52 | Hızlandırma | Uygulandı | L | Klip süresini azaltma ve izi kaydırma |
| 53 | Ters oynatma | Uygulandı | L | Kare ve ses örneğini ters yönde okuma |
| 54 | Kare dondurma | Uygulandı | L | Ayrı sessiz tutma aralığı |
| 55 | Hız rampası | Uygulandı | L | Çok düğümlü zaman haritası |
| 56 | Velocity Curve | Uygulandı | L | Düğüm ve eğim düzenleme |
| 57 | Optical Flow | Koşullu | Bekliyor | Vision vektörleriyle iki yönlü ara kare. Uyumlu Metal ve Vision gerektirir |
| 58 | Frame blending | Uygulandı | Bekliyor | İki komşu gösterim zamanını karıştırma |
| 59 | Zaman eşleme | Uygulandı | L | Kaynak saniyesini belirli oynatma karelerine bağlama |
| 60 | Perde koruma | Uygulandı | L | Yerel dalga biçimi eşlemeli örtüşme. Aşırı hızlarda kalite ayrıca ölçülmeli |

## 7. Geçişler

[CanvasFX.swift](CanvasFX.swift) · [Renderer.swift](Renderer.swift) · [Keys.swift](Keys.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 61 | Cross dissolve | Uygulandı | Bekliyor | Eğrili karışım |
| 62 | Dip to black | Uygulandı | Bekliyor | Siyah üzerinden geçiş |
| 63 | White flash | Uygulandı | Bekliyor | Flaş azaltma ayarına bağlı geçiş |
| 64 | Whip pan | Uygulandı | Bekliyor | Yönlü kaydırma ve bulanıklık |
| 65 | Zoom | Uygulandı | Bekliyor | Açıya bağlı odak |
| 66 | Spin | Uygulandı | Bekliyor | Dönüş ve ölçek |
| 67 | Blur | Uygulandı | Bekliyor | Bulanıklığın çapraz karışımı |
| 68 | Glitch | Uygulandı | Bekliyor | Kanal ve şerit kaymaları |
| 69 | Mask reveal | Uygulandı | Bekliyor | Yönlü gradyan maskesi |
| 70 | Match cut | Uygulandı | Bekliyor | Görsel odak farkına göre hizalı kesme |

## 8. Görsel efektler

[CanvasFX.swift](CanvasFX.swift) · [Renderer.swift](Renderer.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 71 | Hareket bulanıklığı | Uygulandı | Bekliyor | Yönlü Core Image filtresi |
| 72 | Glow | Uygulandı | Bekliyor | Yumuşak ışık efekti |
| 73 | Bloom | Uygulandı | Bekliyor | Işık taşması |
| 74 | RGB Split | Uygulandı | Bekliyor | Renk kanallarını kaydırma |
| 75 | Kromatik sapma | Uygulandı | Bekliyor | Renk kanallarını farklı oranda ölçekleme |
| 76 | Kamera sarsıntısı | Uygulandı | Bekliyor | Kareye bağlı kontrollü hareket |
| 77 | Lens distorsiyonu | Uygulandı | Bekliyor | Radyal mercek bükülmesi |
| 78 | Film greni | Kısmi | Bekliyor | Kareye göre değişen ince doku |
| 79 | Vinyet | Uygulandı | Bekliyor | Köşe karartma |
| 80 | Hayalet iz | Uygulandı | Bekliyor | Önceki kaynak kareyle karışım |

## 9. Renk

[Grading.swift](Grading.swift) · [Keys.swift](Keys.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 81 | Pozlama | Uygulandı | Bekliyor | EV ayarı |
| 82 | Kontrast | Uygulandı | Bekliyor | Kontrast katsayısı |
| 83 | Doygunluk | Uygulandı | Bekliyor | Renk yoğunluğu |
| 84 | Parlak alanlar | Uygulandı | Bekliyor | Açık tonların kontrolü |
| 85 | Gölgeler | Uygulandı | Bekliyor | Koyu tonların kontrolü |
| 86 | Sıcaklık | Uygulandı | Bekliyor | Nötr beyaz dengesi |
| 87 | Tint | Uygulandı | Bekliyor | Renk kayması |
| 88 | HSL | Uygulandı | Bekliyor | Seçilen hedef ton ve genişlikte HSL dönüşümü |
| 89 | RGB eğrileri | Uygulandı | L | Kırmızı, yeşil, mavi ve ana kanal için beşer düğüm. Eğri çizimi, sürükleme, yumuşak kübik geçiş ve zamanlama anahtarları |
| 90 | LUT | Uygulandı | Bekliyor | Yerel 3B .cube dosyası ve karışım oranı |

## 10. Maske ve kompozit

[Tracking.swift](Tracking.swift) · [CanvasFX.swift](CanvasFX.swift) · [Grading.swift](Grading.swift) · [MediaIO.swift](MediaIO.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 91 | Dikdörtgen | Uygulandı | Bekliyor | Konum, boyut ve açı |
| 92 | Daire | Uygulandı | Bekliyor | Eliptik sınır |
| 93 | Lineer | Uygulandı | Bekliyor | Döndürülebilen geçiş alanı |
| 94 | Serbest maske | Uygulandı | Bekliyor | Dokunarak çizilen kapalı yol |
| 95 | Maske takibi | Kısmi | Bekliyor | Vision nesne kutusu ve konum anahtarları. Şekil deformasyonu yapılmaz |
| 96 | Feather | Uygulandı | Bekliyor | Maske kenarını yumuşatma |
| 97 | Chroma key | Uygulandı | Bekliyor | Renk toleransı ve sızıntı azaltma |
| 98 | Arka plan kaldırma | Koşullu | Bekliyor | Vision ön plan örnekleri. Uygun aygıt ve saptanabilir özne gerekiyor |
| 99 | Karışım kipleri | Uygulandı | Bekliyor | Katman karışımı ve Metal destekli Core Image bağlamı |
| 100 | Resim içinde resim | Uygulandı | L | Yeni görüntü katmanında yerleşim ve boyut |

## 11. Yazı ve tipografi

[TextPanel.swift](TextPanel.swift) · [Typography.swift](Typography.swift) · [Tracking.swift](Tracking.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 101 | Yazı katmanı | Uygulandı | L | Core Text ile bağımsız piksel çıktısı |
| 102 | Yazı tipi | Uygulandı | Bekliyor | Aile seçimi ve arama |
| 103 | Özel font | Uygulandı | Bekliyor | Yerel OTF ve TTF kaydı |
| 104 | Harf aralığı | Uygulandı | Bekliyor | Kern kontrolü |
| 105 | Yazı gölgesi | Uygulandı | Bekliyor | Gölge alfa kontrolü |
| 106 | Kontur | Uygulandı | Bekliyor | Renk ve kalınlık |
| 107 | Degrade | Uygulandı | Bekliyor | İki renkli dolgu |
| 108 | Daktilo | Uygulandı | Bekliyor | Zamana göre açılan metin |
| 109 | Kinetik tipografi | Uygulandı | Bekliyor | Giriş ölçeği ve çıkış hareketi |
| 110 | Yazı takibi | Koşullu | Bekliyor | Video hedefinden yazı konum anahtarları |

## 12. Altyazı

[SpeechLab.swift](SpeechLab.swift) · [EditTiming.swift](EditTiming.swift) · [TextPanel.swift](TextPanel.swift) · [Typography.swift](Typography.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 111 | Konuşma tanıma | Koşullu | Bekliyor | İzinli, cihaz içi Speech modeliyle 46 saniyelik parçalar |
| 112 | Sözcük zamanlama | Koşullu | L | Konuşma segmentinin başı ve sonu |
| 113 | Türkçe çeviri | Koşullu | Bekliyor | Apple Translation ve gerekli yerel dil çifti. Satır zamanları korunur |
| 114 | Çoklu dil | Koşullu | L | Dil başına ayrı katmanlar. Destek tanıma ve çeviri modeline göre değişir |
| 115 | SRT içe aktarma | Uygulandı | L | UTF-8 süre kontrolü ve satır ayrıştırma |
| 116 | SRT dışa aktarma | Uygulandı | L | Dile göre seçilen satırlardan zaman kodlu belge |
| 117 | Karaoke | Uygulandı | Bekliyor | Belirteçler ve zaman pencereleri |
| 118 | Etkin sözcük | Uygulandı | Bekliyor | Belirteçle eşlenen Core Text vurgu rengi |
| 119 | Altyazı stilleri | Uygulandı | L | Aynı dilin kilitsiz satırlarına stil aktarımı |
| 120 | Zamanlama editörü | Uygulandı | L | Satır ve kelime bazında süre, başlangıç, bitiş ve içerik |

## 13. Ses motoru

[MixerPanel.swift](MixerPanel.swift) · [SoundDesign.swift](SoundDesign.swift) · [SoundRender.swift](SoundRender.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 121 | Seviye | Uygulandı | L | Stereo kanal kazancı |
| 122 | Fade-in | Uygulandı | L | Saniye cinsinden giriş |
| 123 | Fade-out | Uygulandı | L | Saniye cinsinden çıkış |
| 124 | 10 bant EQ | Uygulandı | L | 31,25 Hz ile 16 kHz arasında tepe filtreleri |
| 125 | Bass boost | Uygulandı | L | 92 Hz geniş bant bas kontrolü |
| 126 | Kompresör | Uygulandı | L | Seviyeye bağlı kazanç |
| 127 | Limiter | Uygulandı | L | dB cinsinden çıkış tavanı |
| 128 | Gürültü azaltma | Uygulandı | L | Beş frekans bölgesinin yerel gürültü tabanına göre yumuşak azaltma. Testte 440 Hz ölçüm sinyali kullanıldı |
| 129 | Vokal ayırma | Kısmi | Bekliyor | Core ML bağdaştırıcısı. Uyumlu 48 kHz stereo model dahil değil |
| 130 | Normalizasyon | Uygulandı | L | Kaynağın ölçülen tepe genliğine göre kazanç |

## 14. Ritim

[AudioPulse.swift](AudioPulse.swift) · [SoundDesign.swift](SoundDesign.swift) · [MixerPanel.swift](MixerPanel.swift) · [Direction.swift](Direction.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 131 | BPM | Uygulandı | L | Vuruş aralıklarından tempo tahmini |
| 132 | Beat marker | Uygulandı | L | Dalga biçiminden elde edilen başlangıçlar |
| 133 | Drop | Uygulandı | L | Sessiz ve güçlü bölüm farkı ile bas başlangıcı |
| 134 | Bas geçişleri | Uygulandı | L | Düşük frekans bandında enerji farkı |
| 135 | Ritmik kesme | Uygulandı | L | Seçilen videoları her N işarette bölme |
| 136 | Beat Shake | Uygulandı | Bekliyor | Zamanlı sarsıntı anahtarları |
| 137 | Beat Zoom | Uygulandı | L | Zamanlı ani zoom anahtarları |
| 138 | Beat Flash | Uygulandı | L | Kısa aralıklı tekrarları sınırlanan flaş anahtarları |
| 139 | Müzik yapısı | Uygulandı | Bekliyor | Vuruş, drop ve sahne önemini eşleme. Nakarat etiketi tahmin edilmez |
| 140 | Ritim ızgarası | Uygulandı | Bekliyor | Kaydırma, işaret ekleme ve silme, elle tempo |

## 15. Kare analizi

[FrameCore.h](FrameCore.h) · [FrameScan.swift](FrameScan.swift) · [Curation.swift](Curation.swift) · [MediaIO.swift](MediaIO.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 141 | Her kare | Uygulandı | F · A | AVAssetReader sunum örnekleri, gerçek sayaç, zaman ve önbellek |
| 142 | Sahne tespiti | Uygulandı | F · A | Kesimlerden ve görsel değişimden sahne aralığı |
| 143 | Plan sınırı | Uygulandı | F · A | Flaş dönüşünü kesimden ayırma |
| 144 | Hareket | Uygulandı | F | Ardışık piksellerden hareket ve enerji |
| 145 | Nesne takibi | Kısmi | Bekliyor | Vision hedef kutusu ve görsel belirginlik. Kimlik tanıma yok |
| 146 | Yüz bölgesi takibi | Kısmi | Bekliyor | Yüz kutusu ve kareler arası takip. Anime yüzlerinin saptanması garanti edilmez |
| 147 | Netlik | Uygulandı | L | Yerel ayrıntı ve kenar ölçümü |
| 148 | Benzer sahneler | Uygulandı | L | Görsel imza eşleşmesi |
| 149 | Boş sahneler | Uygulandı | L | Hareketsiz, tekdüze ve kart niteliğindeki içerikleri eleme |
| 150 | Görsel puan | Uygulandı | L | Netlik, ışık, hareket, belirginlik ve sahne süreleri |

## 16. Referans analizi

[FrameScan.swift](FrameScan.swift) · [StyleTiming.swift](StyleTiming.swift) · [Direction.swift](Direction.swift) · [DirectorPanel.swift](DirectorPanel.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 151 | Yerel referans | Uygulandı | Bekliyor | Photos veya Files videosu. Kaynak kareler üretilen montaja kopyalanmaz |
| 152 | Kesim zamanları | Uygulandı | L | Referansa ait zaman listesi |
| 153 | Geçiş tahmini | Kısmi | L | Baskın geçiş türünün sinyallerden tahmini |
| 154 | Zoom eğrisi | Kısmi | L | Plan başına değişen ölçek tahmini |
| 155 | Sarsıntı | Kısmi | L | Hareket vurgularını izlere aktarım |
| 156 | Speed ramp | Kısmi | L | Referans zaman bölümlerinin göreli hızları |
| 157 | Renk stili | Kısmi | L | Kontrast, renk ve sıcaklık ölçümü |
| 158 | Metin hareketi | Kısmi | L | Yazı kutusunun yeri ve alan değişiminden tahmin |
| 159 | Ritim ve görüntü | Kısmi | L | Vuruşa yakın kesim oranı |
| 160 | Düzenlenebilir profil | Uygulandı | L | Tempo, hareket, geçiş, yazı ve renk kontrolleri |

## 17. AI kurgu yönetmeni

[Direction.swift](Direction.swift) · [Planner.swift](Planner.swift) · [Curation.swift](Curation.swift) · [DirectorPanel.swift](DirectorPanel.swift) · [Operations.swift](Operations.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 161 | Doğal dil | Koşullu | L | Türkçe ve İngilizce komut kuralları, uygun cihazda isteğe bağlı Foundation Models |
| 162 | Otomatik sahne seçimi | Uygulandı | L | Uygun adayları puanlama ve eleme |
| 163 | Otomatik zaman çizelgesi | Uygulandı | L | Doğrulanan üç alternatif ve düzenlenebilir klipler |
| 164 | Akıllı dikey kadraj | Uygulandı | Bekliyor | 9:16 tuvalde odak koordinatını izleme |
| 165 | Güçlü açılış | Uygulandı | L | Yüksek puanlı ilk plan ve üç saniye sınırı |
| 166 | Duygusal tempo | Kısmi | Bekliyor | Hareket yoğunluğu ve stil kuralları. Duygu tanıma modeli değil |
| 167 | Efekt önerisi | Uygulandı | Bekliyor | Stilden türetilen ve uygulamadan önce gösterilen efektler |
| 168 | Geçiş önerisi | Uygulandı | L | Stil ve referans üzerinden düzenlenebilir geçiş |
| 169 | Revizyon | Uygulandı | L | Komutu seçili kliplere veya ana kanala uygulama |
| 170 | AI işlemini geri al | Uygulandı | Bekliyor | Tek değişiklik ve eski sürüme dönüş |

## 18. Anime stilleri

[Direction.swift](Direction.swift) · [CanvasFX.swift](CanvasFX.swift) · [Renderer.swift](Renderer.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 171 | Rage Edit | Uygulandı | L | Hız, sarsıntı ve vurgu |
| 172 | Phonk Edit | Uygulandı | L | Glitch, hız eğrisi ve renk ayrımı |
| 173 | Velocity Edit | Uygulandı | L | Zaman eğrisi ve hareket bulanıklığı |
| 174 | Emotional AMV | Uygulandı | L | Uzun planlar ve yumuşak geçiş |
| 175 | Cinematic AMV | Uygulandı | L | Siyah üzerinden geçiş, gren ve renk eğrileri |
| 176 | Dark Aura | Uygulandı | L | Düşük pozlama ve hayalet iz |
| 177 | Manga Panel | Uygulandı | L | Tek renkli noktalı baskı ve maske |
| 178 | Impact Frames | Uygulandı | L | Darbe kontrastı ve ritim |
| 179 | Anime speed lines | Uygulandı | L | Karelerle değişen radyal çizgiler |
| 180 | Loop ending | Uygulandı | L | Son görüntüyü açılışa bağlama ve döngülü önizleme |

## 19. Kadraj ve iyileştirme

[Model.swift](Model.swift) · [MotionStudy.swift](MotionStudy.swift) · [Renderer.swift](Renderer.swift) · [CanvasFX.swift](CanvasFX.swift) · [Keys.swift](Keys.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 181 | 9:16 | Uygulandı | L | Dikey tuval |
| 182 | 16:9 | Uygulandı | L | Yatay tuval |
| 183 | 1:1 | Uygulandı | L | Kare tuval |
| 184 | 4:5 | Uygulandı | L | Dikey gönderi |
| 185 | Özne merkezleme | Uygulandı | Bekliyor | Yumuşatılmış odak yolu |
| 186 | Stabilizasyon | Kısmi | L | Kare süreleriyle ağırlıklandırılmış doğrusal hareket ölçümü. Kesme ve parlama sınırları, kırpma ve sabit kenar payları hesaba katılır. Dönme telafisi yok |
| 187 | Keskinleştirme | Kısmi | Bekliyor | Sınırlı parlaklık keskinliği |
| 188 | Görüntü gürültüsü | Uygulandı | Bekliyor | Core Image gürültü azaltma |
| 189 | Upscale | Kısmi | Bekliyor | Lanczos ölçekleme ve hafif ayrıntı. Üretken çözünürlük modeli kullanılmaz |
| 190 | Karşılaştırma | Uygulandı | Bekliyor | Basılı tutarak özgün kareye dönüş |

## 20. Dışa aktarma

[Delivery.swift](Delivery.swift) · [App.swift](App.swift) · [Operations.swift](Operations.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 191 | 720p | Uygulandı | Bekliyor | Kısa kenar 720 piksel |
| 192 | 1080p | Uygulandı | Bekliyor | Kısa kenar 1080 piksel |
| 193 | 4K | Koşullu | Bekliyor | Kısa kenar 2160 piksel. Kodlayıcı ve kaynak sınırlarına bağlı |
| 194 | Kare hızı | Uygulandı | L | 24, 25, 30 ve 60 fps, tüm proje sürelerini ölçekleme |
| 195 | H.264 | Uygulandı | Bekliyor | AVAssetWriter video çıkışı |
| 196 | HEVC | Koşullu | Bekliyor | Desteklenen aygıtta HEVC çıkışı |
| 197 | Bit hızı | Uygulandı | Bekliyor | Hedef ortalama 1–150 Mbps, sonuç içeriğe göre değişebilir |
| 198 | Sesli çıktı | Uygulandı | Bekliyor | 48 kHz stereo AAC, 128–320 kbps seçimi |
| 199 | İlerleme ve iptal | Uygulandı | Bekliyor | Miks ve yazılan kareler üzerinden durum, yarım dosya temizliği |
| 200 | Filigransız dışa aktarma | Uygulandı | Bekliyor | MP4, Photos ekleme izni, Files seçicisi ve paylaşım |

## 21. Kullanım ve sistem

[App.swift](App.swift) · [Home.swift](Home.swift) · [Glass.swift](Glass.swift) · [Projects.swift](Projects.swift) · [Transport.swift](Transport.swift) · [Pulse.swift](Pulse.swift)

| # | Özellik | Kaynak durumu | Test kanıtı | Kapsam ve sınır |
|---:|---|---|---|---|
| 201 | Liquid Glass | Uygulandı | Bekliyor | Sistem camı, açık zemin ve azaltılmış şeffaflık desteği |
| 202 | 120 Hz uyumu | Kısmi | Bekliyor | ProMotion tercihi, ekran üst sınırına uyarlanmış CADisplayLink. Fiziksel FPS ölçümü yok |
| 203 | Light, Dark, System | Uygulandı | Bekliyor | Açık varsayılan ve kalıcı görünüm tercihi |
| 204 | Haptikler | Koşullu | Bekliyor | Sistem haptikleri ve kapatma ayarı |
| 205 | Geri al ve yinele | Uygulandı | Bekliyor | Bellek içi geçmiş, diskte önceki sürümler |
| 206 | Dynamic Island | Kısmi | Bekliyor | ActivityKit ve WidgetKit uzantısı. Uyumlu iPhone, imza ve izin gerekli |
| 207 | Önbellek | Uygulandı | L | Kare, PCM ve proxy önbelleği, elle veya kapanışta temizleme |
| 208 | Depolama | Uygulandı | L | Proje, geçici dosya ve tahmini çıktı boyutu |
| 209 | Türkçe ve İngilizce | Kısmi | Bekliyor | İki arayüz dili. Alt düzey bazı hata ve tanı mesajları tek dilde |
| 210 | Yerel gizlilik | Uygulandı | Bekliyor | İşleme cihazda, medya gönderen sunucu veya gömülü anahtar yok, proje verileri yedekleme dışında |
