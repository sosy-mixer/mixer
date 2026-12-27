# Sosy Edit AI

iPhone için SwiftUI video editörü. Proje biçimi, medya dosyaları ve kurgu işlemleri cihazda kalır. Bu dalın hedefi iOS 26 ve sonrası, arm64. Editörün çalışması Expo Go gerektirmez. Expo burada Mac üzerinde uygulama paketini oluşturan derleme hizmetidir.

[210 özellik ve sınırlar](FEATURES.md) · [Gerçek test çıktıları](TESTS.md) · [iPhone tasarım karşılaştırması](DESIGN.md) · [Expo iş akışı](.eas/workflows/sosyedit.yml) · [Paketleme](build.sh)

## İlk kurgu

1. **Yeni proje** ile tuvali ve FPS değerini seç. Normal projede medya doğrudan zaman çizelgesine gider. **AI Kurgu** ile başlarsan videolar aday havuzuna alınır. Dikey kısa film için 9:16 ve 30 fps ile başlayabilirsin.
2. **Medya** bölümünden Fotoğraflar veya Dosyalar ile kendi videolarını, fotoğraflarını ve sesini seç. Ses dalga biçimi yerel dosyadan hesaplanır. Bir klibin menüsünden önizleme için 720p kopya oluşturabilirsin. Dışa aktarma orijinalleri kullanır.
3. Asistanı aç. İstersen kullanım hakkın olan yerel bir referans videosunu **Referans** ile seç. Referansın görüntüsü veya sesi çıktı klibi yapılmaz. Kesimler, kamera hareketi ve renk değerleri ölçümlere dayalı tahminlerdir. Profil bölümünde düzenlenebilir.
4. Stil ve hedef süre seç. **Üç kurgu oluştur** veya komut alanına “Bana agresif bir anime edit yap, drop geldiğinde zoom ve flash kullan” yazıp önerilen **Planı uygula**. Drop yoksa önce **Ritim** bölümünden konum ekle. Otomatik altyazı için klip sesinin dilini seç. Manuel metin ve sabitlenmiş satırlar korunur.
5. Her adayın görüntüleri, efektleri ve anahtar kareleri düzenlenebilir. Değişmemesi gereken klipleri kilitle. Yeni kurgu, V1 üzerindeki kilitsiz ve grup dışında kalan görüntüleri değiştirir. Düzenlemen yeterince farklıysa **Geçmiş** üzerinden kayıt noktası al. Önceden üretilmiş bir alternatife dönmek o kurgunun başlangıç ayarlarını yükler.
6. Boş izde sürükleyerek zaman çizelgesini kaydır, iki parmakla ölçekle. Bir klibe dokununca araçları değişir. Seçili klibi sürükleyerek taşı veya başka bir klibin üstüne bırakarak sıralamayı değiştir. Kesimin sağındaki klipten **Geçiş** seç. Kaynak görüntüyü kontrol etmek için karşılaştırma düğmesine basılı tut.
7. Sağ üstteki dışa aktarma simgesinden boyutu, kodlayıcıyı, kare hızını ve bit hızını seç. FPS değişikliği proje zamanlamasını yeniden hesaplar. **MP4 oluştur** ile render boyunca uygulamayı açık tut. Doğrulama tamamlandığında Dosyalar veya Fotoğraflar'a kaydet. Ses veren bir katman yoksa AAC kanalı sessiz olur.

## Veri ve modeller

- Bu uygulamada video yükleme sunucusu, kullanıcı hesabı ve gömülü API anahtarı yok. Dosya seçicinin iCloud'dan getirdiği içerik ve iOS dil paketi indirmeleri işletim sistemi yönetimindedir.
- Türkçe ve İngilizce yönergeler önce yerel kurallara dönüştürülür. Kural yetmediğinde, ayarlarda izinli ve aygıtta kullanılabilir durumdaysa Foundation Models devreye girer. Desteklenmeyen komutta bir kurgu uydurulmaz.
- Ses tanıma cihaz içi Speech gerektirir. Otomatik konuşma tanıma, dil dosyasının ve iznin varlığına bağlıdır. Türkçe çeviride satır süreleri kullanılır. SRT girdisi, özgün kelime süreleri varmış gibi değerlendirilmez.
- Vokal ayırmak için kullanıcı tarafından sağlanan uyumlu Core ML modeli gerekir. Giriş 48 kHz stereo PCM, tek bir [1, 2, N] dizisi. N aralığı 2048–960000 örnektir. Vokal çıkışı aynı şekle sahip olmalı. Tek çıkış veya adında vocal bulunan bir çıkış tanınır. Model ağırlığı pakete eklenmedi.
- Görsel önem, hareket ve kutu takibi karakter kimliğini kanıtlamaz. Elverişsiz bir klipte kurgu hedeften kısa kalabilir. Vision, Apple Intelligence, Live Activities, 4K, HEVC ve yüksek yenileme hızının desteği cihaza ve izinlere bağlıdır.
- Proje klasörü otomatik iCloud yedeklemesinden hariç tutulur. Uygulamayı silmeden önce taşınabilir **.sosyedit** paketini Dosyalar'a kaydet. Bu dosya proje ve içe aktarılan medyayı birlikte taşır. Bu yüzden paylaşırken referansları, sesleri ve yazı tipi lisansını da kontrol et. Cihazdaki sürüm arşivi, önbellek ve kişisel Core ML modeli pakete girmez.

## Derleme

Bu dal bağımsız bir iOS hedefidir. Başka bir uygulamanın kodunu paketlemez. Uygulama ile Live Activity uzantısı Swift derleyicisiyle oluşturulur. Çalıştırma komutları depo kökünde macOS ve Xcode 26.6 içindir.

```bash
export RUNNER_TEMP="$(mktemp -d)"
bash ci.sh apple
bash ci.sh render
bash Tests/simulator.sh
bash build.sh
```

**SosyEditAI.ipa** çıktısı Apple dağıtım sertifikasıyla imzalanmaz. ESign ile kurulum için iPhone'a uygun geçerli imza ve profil gerekir. Uygulama ve içerdiği **Pulse.appex** birlikte imzalanmalı. Uygulama kimliğini değiştirirsen uzantı kimliğinin ön eki de buna uymalıdır. Fiziksel iPhone kurulumu ve App Store dağıtımı bu dalda doğrulanmadı.

Expo bağlı dalda yayın derlemesi başlatır. Yalnızca doğrulama amaçlı commit'ler `[skip eas]` taşır. GitHub kontrolünün başarılı olması veya Swift'in derlenmesi, Expo'nun IPA yayımladığı anlamına gelmez. Son yapıda **SosyEditAI · iPhone arm64** sonucunun başarılı olduğunu kontrol et. İndirilecek dosya **Artifacts → SosyEditAI** içindeki **SosyEditAI.ipa** dosyasıdır. **XcodeResult** yalnızca hata özeti içerir.
