# AnimeFlow

iOS 26 ve üzeri için dikey video editörü. Uygulamanın arayüzü Türkçe. Analiz ve kurgu için videolar iPhone üzerinde işlenir.

## İlk kurgun

1. **Referans** ile kullanma iznin olan bir videoyu seç. İstersen bunu atlayıp doğrudan kliplerini seçebilirsin.
2. İstersen **Müzik** ile kendi ses dosyanı ekle. Uygulama, sesin güçlendiği anları ölçer ve yakın kesimleri bu vuruşlara taşır.
3. **Klip seç** ile Fotoğraflar'dan veya klasör simgesiyle Dosyalar'dan videoları içe aktar. Bir seçimde en çok 24 video alabilirsin.
4. **Dengeli**, **Hızlı** ve **Akıcı** seçeneklerini karşılaştır. Süreyi 15, 30, 45 veya 60 saniye seçebilirsin. Kaynaklar kısa ise önerilen kurgu da kısalır.
5. **Klip** bölümünde sırala, kırp, çoğalt ve kadrajı kaydır. **Efekt** ile görünümü, **Ses** ile iki ses kanalını değiştir. Üstteki ok önceki kurguyu geri getirir.
6. Paylaş düğmesiyle 9:16 MP4 oluştur. İlk denemede 1080 × 1920 ve 30 FPS önerilir. 2160 × 3840 veya 60 FPS dışa aktarma cihazın kodlayıcısına bağlıdır. Düşük kare hızlı görüntüden yeni hareket üretilmez. Tamamlanmış dosyalar **Dışa aktarılanlar** bölümünde tutulur.

Kurguyu yeniden üreten işlemler elle yapılan düzenlemeleri değiştirebilir. Uygulamayı kapatmadan önce sonucu dışa aktar. Açık proje ve geri alma geçmişi bellektedir.

## Kare raporu

Üstteki dalga simgesinden dosyayı seç. Tek tek ileri veya geri git, kaynak zamanını ve ölçümleri incele. **CSV raporu oluştur** her sunum karesi için bir satır üretir. CSV'de kare numaraları 1'den başlar. `pts_seconds` özgün zaman damgasıdır. Ekrandaki süre ise görüntü kanalının başlangıcına göredir.

- İlk geçişte AVAssetReader gösterilecek örnekleri sayar. Yalnızca kod çözmek için işaretlenmiş örnekler dışarıda kalır. İkinci geçişte her kare görüntü olarak çözülür. Eşit görünen kareler, kısa flaşlar ve değişken kare hızı korunur. Eksik okuma tamamlanmış sayılmaz.
- Zamanlamada FPS çarpımı kullanılmaz. Her karenin gerçek sunum zamanı okunur. Piksel ölçümleri için yönü düzeltilen görüntünün uzun kenarı 192 piksele ölçeklenir. Bu ölçekleme çıktı videosunun çözünürlüğünü belirlemez.
- Apple Vision odak bölgesi ve yazı kutularını arar. Bir istek çalışmazsa piksel ölçümleri sürer. Rapordaki iki Vision sayacı başarılı istekleri ayrı ayrı gösterir.
- `cut_candidate` yüksek görüntü farkını, `cut` kabul edilen sahne kesimini belirtir. Tek karelik flaşın geri dönüşü ayrıca kontrol edilir. Hareket, yaklaşma, efektler, sarsıntı ve metin konumu görüntüden tahmin edilir.
- Referans sahnelerinden zaman aralıkları, hareket dağılımı, renk, flaş ve sarsıntı noktaları çıkarılır. Bunlar kliplere süreleriyle orantılı uygulanır. Referansın görüntüsü ve sesi çıktıya eklenmez. Kurguda yalnızca içe aktardığın kaynaklar kullanılır.
- Her kare analize girer. Kurgu için her 200 ms aralığından en güçlü aday seçilir. Zaman çizelgesinin küçük resimleri analiz tamamlandıktan sonra üretilir.

## Trendler ve gizlilik

**Trendler** sayfasında YouTube Data API v3 anahtarıyla son 7 günden en fazla 180 saniyelik sonuçlar sıralanır. İlk ölçüm yayın tarihinden itibaren saatlik ortalamayı, en az beş dakika arayla yapılan ölçümler izlenme artışını kullanır. Arama anahtarı yalnızca o ekran açıkken bellekte tutulur. İstatistikler için kimlik, zaman ve izlenme sayısı cihazda saklanır.

TikTok ve Instagram aramaları kendi sitelerinde açılır. Trend listesi otomatik video indirmez. Görüntü analizi için kullanma iznin bulunan dosyayı seçmen gerekir. **JSON al** ile 2 MB'a kadar veri aktarılabilir. Her satırda `id`, `title`, `url`, `views` ve ISO 8601 biçiminde `published` alanları olan bir JSON dizisi kullan. Tarih son yedi gün içinde, URL desteklenen platformlardan birine ait ve HTTPS olmalıdır.

Konuşmayı yazıya dönüştürme iOS'un cihaz içi dil desteğine bağlıdır. Çeviri için dil paketi gerekebilir. Kurgu komutları kullanılabiliyorsa Apple Foundation Models ile yorumlanır. Desteklenmeyen cihazlarda belirli Türkçe komutlar yerel kurallarla çalışır. Yeni bir model eğitilmez.

## Derleme

- macOS ve Xcode 26 ile proje kökünde `bash build.sh` çalıştır. Betik iPhone arm64 uygulamasını ve Pulse Live Activity eklentisini derleyip `AnimeFlow.ipa` oluşturur. IPA imzasızdır. Kendi sertifikan ve uygun uygulama tanımlayıcılarınla imzala.
- Expo'daki iş akışı `.eas/workflows/animeflow.yml` dosyasından aynı betiği çağırır. Başarılı çalışmada iPhone işinin **Artifacts** bölümündeki **AnimeFlow** kaydını aç.
- Derleme betiği iki çalıştırılabilir dosyanın arm64 mimarisini, plist dosyalarını ve arşiv bütünlüğünü kontrol eder. Bu kontroller cihazda oynatma veya dışa aktarma doğrulaması sağlamaz.
- Testler için `Tests/AllFrames.py` dosyası FFmpeg, FFprobe, Python 3 ve GCC ile 30 saniyelik 60 FPS bir test kaynağı üretir. `Tests/VariableRate.py` 207 karelik değişken süreli kaynağın zamanlarını ve kesim yerlerini denetler. `Tests/CheckTiming.swift` kesimleri, hareket dağılımını, üç öneriyi ve referansın çıktıya girmediğini sınar. `Tests/CheckFrames.swift` macOS üzerinde AVFoundation ile değişken zaman aralıklı video oluşturup asıl tarayıcıyı sınar.
