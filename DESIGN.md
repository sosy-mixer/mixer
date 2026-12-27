# Sosy Edit AI · iPhone görünüm karşılaştırması

Kullanıcının daha önce paylaştığı iki iPhone ekranındaki ölçüleri referans aldım. Kaynak ekran görüntüleri bu herkese açık depoya eklenmedi. Editörde kişisel medya kullanmadım.

| Öğe | iPhone referansı | Sosy Edit AI |
|---|---|---|
| Ana ekran kenar boşluğu | Mixer ana ekranında kart yaklaşık 34 / 736 piksel içeride, genişliğin %4,6'sı. | [Home](Home.swift) yanlarda 20 pt kullanıyor. 402 pt genişlikte %5,0. |
| Araç yerleşimi | İstek ekranında alt cam çubuk kenardan yaklaşık 23 / 589 piksel içeride, genişliğin %3,9'u. | [Editor](Editor.swift) yanlarda 12 pt bırakıyor. 402 pt genişlikte %3,0. Yatay kayan araçlar ve AI düğmesi aynı hizada. |
| Zeminin okunurluğu | Açık zemin, koyu yazı, küçük mor vurgu ve yarı saydam kartlar. | [Glass](Glass.swift) kırık beyaz taban, indigo vurgu ve iOS 26 cam malzemesi kullanıyor. Varsayılan açık. Koyu ve sistem seçenekleri de mevcut. |
| İçerik | Referans uygulamalarda medya ya da yanıt kartı odakta. | Önizleme ve kaydırılabilen kurgu izleri ayrı. Normal oynatmada araç çubuğu videonun üstüne gelmiyor. Genişletilmiş efekt panelinde ayrı bir önizleme var. |
| Etkileşim | Referansın alt menüsü sabit bir kapsül içinde. | Kurguya ait düğmeler seçili katmana göre değişiyor. İleri, geri, oynat, karşılaştır ve tam ekran alanları 44 pt hedefliyor. Cam paneli kapatmak için sürükleme veya onay düğmesi var. |

Kaynak renkleri `#F8F8FB` ve `#524AE8`. Düz renkte sRGB göreli parlaklık hesabı indigo üzerinde beyaz metin için yaklaşık **6,00:1**, açık zeminde indigo için **5,67:1** veriyor. Video, saydamlık ve titreşimli içerik üzerindeki gerçek kontrast ayrıca ölçülmelidir. Bu oranlar fiziksel ekran ölçümü değildir.


Bu bölüm kaynak ölçülerini karşılaştırır. iPhone simülatörü ve fiziksel cihaz görüntüleri henüz doğrulanmadı.
