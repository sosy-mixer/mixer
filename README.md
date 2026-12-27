# Sosy Edit AI

iPhone için SwiftUI video editörü. Proje biçimi, medya dosyaları ve kurgu işlemleri cihazda kalır. Bu dalın hedefi iOS 26 ve sonrası, arm64. Editörün çalışması Expo Go gerektirmez. Expo burada Mac üzerinde uygulama paketini oluşturan derleme hizmetidir.

[210 özellik ve sınırlar](FEATURES.md) · [Gerçek test çıktıları](TESTS.md) · [iPhone tasarım karşılaştırması](DESIGN.md) · [Expo iş akışı](.eas/workflows/sosyedit.yml) · [Paketleme](build.sh)

## iOS paketi

İmzalanmamış iPhone arm64 paketi · iOS 26 ve üzeri · **1.0 (6)** · [kaynak 421cd1ac2](https://github.com/sosy-mixer/mixer/tree/421cd1ac2103b4a8624e1a28912b30f576723e02)

[Expo derlemesini aç](https://expo.dev/accounts/sosy11s-team/projects/sosy/workflows/01a2b924-4095-7205-b166-d384a73f3f91#job-01a2b924-42c4-7f0d-b975-c749d87fe4db) → **Artifacts** → **SosyEditAI** → **SosyEditAI.ipa**. Expo bağlantısı takım oturumu gerektirebilir. Expo’nun GitHub'a bildirdiği sonuç `Job has succeeded.` (2026-12-27 20:17:26 UTC).

Bu iş [paketleme komutunu](https://github.com/sosy-mixer/mixer/blob/421cd1ac2103b4a8624e1a28912b30f576723e02/build.sh) çalıştırır. Ana uygulama ve Pulse uzantısının mimarisi, plist dosyaları, çalıştırılabilir adları, alt sistem sürümü ve ZIP bütünlüğü denetlenir. [İş akışında](https://github.com/sosy-mixer/mixer/blob/421cd1ac2103b4a8624e1a28912b30f576723e02/.eas/workflows/sosyedit.yml) boş paket kabul edilmez. Son adım IPA dosyasının yüklenmesidir.

Ekran videosu veya özel medya paylaşılmadı. iPhone'a kurmak için geçerli bir profille ana uygulamayı ve içindeki **PlugIns/Pulse.appex** uzantısını ve **Frameworks/llama.framework** kitaplığını imzala. Bu pakette Apple dağıtım imzası yok. Fiziksel cihazda kurulum, akıcılık ve işlevlerin tamamı doğrulanmadı.



## İlk kurgu

1. **Yeni proje** ile tuvali ve FPS değerini seç. Normal projede medya doğrudan zaman çizelgesine gider. **AI Kurgu** ile başlarsan videolar aday havuzuna alınır. Dikey kısa film için 9:16 ve 30 fps ile başlayabilirsin.
2. **Video ekle** ile Fotoğraflar veya Dosyalar’ı aç. Müzik ya da sesli bir videodan yalnızca ses için **Ses ekle**’yi kullan. Elle düzenlemede bunlar farklı izlere yerleşir. AI Kurgu'da videolar önce kaynak listesine alınır, ses ayrı bir izde görünür. Ses dalga biçimi yerel dosyadan hesaplanır. Bir klibin menüsünden önizleme için 720p kopya oluşturabilirsin. Dışa aktarma orijinalleri kullanır.
3. Asistanı aç. İstersen kullanım hakkın olan yerel bir referans videosunu **Referans** ile seç. Referansın görüntüsü veya sesi çıktı klibi yapılmaz. Kesimler, kamera hareketi ve renk değerleri ölçümlere dayalı tahminlerdir. Profil bölümünde düzenlenebilir.
4. **AI Kurgu → Cihazdaki model → İndir** ile Qwen3 4B'yi bir kez indir. İstersen aşağıdaki GGUF bağlantısından indirdiğin aynı dosyayı **GGUF** düğmesiyle içeri al. Stil ve hedef süreyi ayarla. “Bana agresif bir anime edit yap, drop geldiğinde zoom ve flash kullan” yazıp **Üç plan öner**’e dokun. Bir planı incele ve **Uygula** ile onayla. Drop yoksa önce **Ritim** bölümünden konum ekle. Yerel altyazı için klip sesinin dilini seç. Manuel metin ve sabitlenmiş satırlar korunur.
5. Her adayın görüntüleri, efektleri ve anahtar kareleri düzenlenebilir. Değişmemesi gereken klipleri kilitle. Yeni kurgu, V1 üzerindeki kilitsiz ve grup dışında kalan görüntüleri değiştirir. Düzenlemen yeterince farklıysa **Geçmiş** üzerinden kayıt noktası al. Önceden üretilmiş bir alternatife dönmek o kurgunun başlangıç ayarlarını yükler.
6. Boş izde sürükleyerek zaman çizelgesini kaydır, iki parmakla ölçekle. Bir klibe dokununca araçları değişir. Seçili klibi sürükleyerek taşı veya başka bir klibin üstüne bırakarak sıralamayı değiştir. Kesimin sağındaki klipten **Geçiş** seç. Kaynak görüntüyü kontrol etmek için karşılaştırma düğmesine basılı tut.
7. Sağ üstteki dışa aktarma simgesinden boyutu, kodlayıcıyı, kare hızını ve bit hızını seç. FPS değişikliği proje zamanlamasını yeniden hesaplar. **MP4 oluştur** ile render boyunca uygulamayı açık tut. Doğrulama tamamlandığında Dosyalar veya Fotoğraflar'a kaydet. Ses veren bir katman yoksa AAC kanalı sessiz olur.

## Veri ve modeller

- Bu uygulamada video yükleme sunucusu, kullanıcı hesabı ve gömülü API anahtarı yok. Dosya seçicinin iCloud'dan getirdiği içerik ve iOS dil paketi indirmeleri işletim sistemi yönetimindedir.
- **Yeni plan** ve **Revizyon** için seçilen ağırlıklar ve llama.cpp kullanılır. Model yokken veya çıktı doğrulanmazsa zaman çizelgesi aynı kalır. Cihazda çalışan dil modeli videonun piksellerini doğrudan görmez. Her kareden elde edilen hareket, keskinlik, parlaklık, konu boyutu, vurgu, önem ve zamanlama değerlerini, varsa referans tahminlerini ve komutunu okur. Aday aralıkları önce boş görüntü, yinelenen plan ve kilit kurallarından geçer.
- En fazla 32 adayın özeti kullanılır. Model üç ayrı JSON taslağında en fazla 16 sahne sırası, hız, vuruş sayısı, efekt, zamanlama, şiddet, geçiş, renk ve kamera hareketi önerir. Kimliği tekrarlanan sahneler bir kez alınır. Sıralama baştan sona modelden gelir. Derecelendirme, vuruş hizalaması ve son değerlerin karelere çevrilmesi uygulamanın işidir. Ne istediğini yanlış anlayabilir. Önizlemede süreyi, sahneleri ve ayarları kontrol et.
- Bir çekimi seç, **Revizyon**'a geç ve örneğin “Sarsıntıyı kaldır” yaz. Yalnızca seçime uygulayabilir, öneriyi atabilir veya uyguladıktan sonra geri alabilirsin. Bu sürümde revizyon parametre, hız, geçiş ve döngü değişiklikleriyle sınırlıdır. Yeni bir sahne sırası için **Yeni plan** kullan. Seçili dosyanın yolunu, metnini ve video içeriğini gönderen bir servis yok.
- Ses tanıma cihaz içi Speech gerektirir. Otomatik konuşma tanıma, dil dosyasının ve iznin varlığına bağlıdır. Türkçe çeviride satır süreleri kullanılır. SRT girdisi, özgün kelime süreleri varmış gibi değerlendirilmez.
- Vokal ayırmak için kullanıcı tarafından sağlanan uyumlu Core ML modeli gerekir. Giriş 48 kHz stereo PCM, tek bir [1, 2, N] dizisi. N aralığı 2048–960000 örnektir. Vokal çıkışı aynı şekle sahip olmalı. Tek çıkış veya adında vocal bulunan bir çıkış tanınır. Model ağırlığı pakete eklenmedi.
- Görsel önem, hareket ve kutu takibi karakter kimliğini kanıtlamaz. Elverişsiz bir klipte kurgu hedeften kısa kalabilir. Vision, yerel model, Live Activities, 4K, HEVC ve yüksek yenileme hızının desteği cihaza ve izinlere bağlıdır.
- Proje klasörü otomatik iCloud yedeklemesinden hariç tutulur. Uygulamayı silmeden önce taşınabilir **.sosyedit** paketini Dosyalar'a kaydet. Bu dosya proje ve içe aktarılan medyayı birlikte taşır. Bu yüzden paylaşırken referansları, sesleri ve yazı tipi lisansını da kontrol et. Cihazdaki sürüm arşivi, önbellek ve kişisel Core ML modeli pakete girmez.

## İndirilebilir modeller

| Model | İndirme | Dosya |
|---|---:|---|
| Qwen3 4B Instruct 2507 · varsayılan | yaklaşık 2,50 GB | [Q4_K_M](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/blob/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf) |
| Qwen2.5 1.5B Instruct | yaklaşık 1,12 GB | [Q4_K_M](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/blob/main/qwen2.5-1.5b-instruct-q4_k_m.gguf) |
| Qwen2.5 0.5B Instruct | yaklaşık 491 MB | [Q4_K_M](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/blob/main/qwen2.5-0.5b-instruct-q4_k_m.gguf) |

**Model ayrıntıları**’nda cihazdan silme, CPU ve Metal, kaynak bağlantısı ve SHA-256 bulunur. IPA dosyasına hiçbir GGUF eklenmez. Ağ bağlantısı yalnızca seçtiğin modeli edinmek için gerekir. Başka bir GGUF, aynı biçimde olsa bile doğrulamadan geçmez. Proxy dosyalarını temizlemek modeli silmez. Manuel Dosyalar içe aktarımı iOS'un geçici kopyası için ek alan gerektirebilir. İndirirken uygulamayı açık tut. Kullanılabilir belleğe göre 4B açılamayabilir. Bu durumda diğer uygulamaları kapat, CPU’yu seç veya daha küçük bir modeli elle yükle. Uygulama modeli otomatik değiştirmez.

[İndirme ve doğrulama](LocalModels.swift) · [Komut kısıtları ve dosya özetleri](ModelSource.swift) · [Sahne ve plan doğrulaması](ModelTimeline.swift) · [llama.cpp](https://github.com/ggml-org/llama.cpp/releases/tag/b13735) · [MIT lisansı](ThirdParty/llama-MIT.txt)

## Derleme

Bu dal bağımsız bir iOS hedefidir. Başka bir uygulamanın kodunu paketlemez. Uygulama ile Live Activity uzantısı Swift derleyicisiyle oluşturulur. Çalıştırma komutları depo kökünde macOS ve Xcode 26.6 içindir.

```bash
export RUNNER_TEMP="$(mktemp -d)"
bash ci.sh apple
bash ci.sh render
bash Tests/simulator.sh
bash build.sh
```

**SosyEditAI.ipa** çıktısı Apple dağıtım sertifikasıyla imzalanmaz. ESign ile kurulum için iPhone'a uygun geçerli imza ve profil gerekir. Uygulama, **Frameworks/llama.framework** ve **PlugIns/Pulse.appex** birlikte imzalanmalı. Çerçeveyi paketten çıkarma. Uygulama kimliğini değiştirirsen uzantı kimliğinin ön eki de buna uymalıdır. Fiziksel iPhone kurulumu ve App Store dağıtımı bu dalda doğrulanmadı.

Expo bağlı dalda yayın derlemesi başlatır. Yalnızca doğrulama amaçlı commit'ler `[skip eas]` taşır. GitHub kontrolünün başarılı olması veya Swift'in derlenmesi, Expo'nun IPA yayımladığı anlamına gelmez. Son yapıda **SosyEditAI · iPhone arm64** sonucunun başarılı olduğunu kontrol et. İndirilecek dosya **Artifacts → SosyEditAI** içindeki **SosyEditAI.ipa** dosyasıdır. **XcodeResult** yalnızca hata özeti içerir.
