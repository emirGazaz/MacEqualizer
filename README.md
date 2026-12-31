<img src="Artwork/Logo.png" width="104" alt="MacEqualizer">

# MacEqualizer

A lightweight menu bar equalizer for macOS 14.2 and later. Built with
SwiftUI and Core Audio. No extra audio driver or third-party dependency.

- Use five bands (±12 dB) or turn on **Advanced** for ten bands (±24 dB).
- Keep separate settings for each output device and mode.
- Switch from **Türkçe** to **English** at the top of the window.

### Custom presets

Adjust the sliders, click **Save as**, enter a name and press **Enter** or click **Save**.
Choose a saved preset from **My presets** to load its bands, preamp and mode
on the selected device. Moving sliders leaves the saved copy unchanged.
A dot marks unsaved edits. Click **Save** to update the selected preset in one
click, or **Save as** to create a copy. Choose **Delete preset** to remove it. Presets stay on your Mac and work across output devices.

Build with `make run` using Xcode or Command Line Tools. The equalizer
starts enabled. Closing the window keeps it running. Turn it on and grant system audio access when prompted.
Audio is processed locally and never saved. Start at low volume and lower
the preamp before boosting bands. Only the default stereo output is processed.

The first release is a preview. The binary is ad hoc signed and has not
been notarized by Apple. macOS may block the download. You can build
from source instead.

For local development, use `make local` with an Apple Development certificate
and open `build/MacEqualizer.app`. Reusing the same signing identity helps
macOS recognize the app across builds. The default ad hoc signature can
cause a new permission prompt when the binary changes.

## Türkçe

macOS 14.2+ için menü çubuğunda çalışan ekolayzır.
SwiftUI ve Core Audio kullanır. Ek sürücü veya paket gerektirmez.

## Başlangıç

Xcode veya güncel Command Line Tools kurulu bir Mac'te proje klasöründen çalıştırın.

```sh
make run
```

Uygulama açılınca kontrol penceresi görünür. Pencereyi kapatsanız da
ses işleme devam eder. Menü çubuğundaki ekolayzır simgesinden tüm ayarlara
ulaşabilir veya **Pencereyi aç** ile ana pencereyi geri getirebilirsiniz.
Oturum açıldığında uygulamanın başlaması için ana pencerede **Mac’e girişte aç**
seçeneğini işaretleyin. Uygulamayı tamamen kapatmak için **Çıkış** düğmesini kullanın.

Ana pencere veya menü çubuğundaki **Türkçe / English** seçicisinden dili
değiştirebilirsiniz. İlk açılışta Türkçe kullanılır. Tercihiniz kaydedilir.
macOS izin pencereleri sistemin dil ayarlarını izler.

**Profil** menüsünden bir çıkış seçin.
Düz, Bas, Vokal veya Tiz ile başlayın. 80 Hz, 250 Hz, 1 kHz, 4 kHz ve
12 kHz bantları ile ön kazanç ±12 dB aralığında ayarlanabilir.

**Gelişmiş** seçeneği 32 Hz, 140 Hz, 500 Hz, 2 kHz ve 8 kHz ekler.
On bandın ve ön kazancın aralığı ±24 dB olur. İlk geçişte mevcut ayarlar
kopyalanır. Sonrasında her cihazın iki modu ayrı kaydedilir. Sıfırla yalnızca
seçili modu etkiler. Yüksek kazanç seste bozulmaya yol açabilir. Bantları
yükseltmeden önce ön kazancı düşürün.

Ekolayzır uygulama başlatıldığında açıktır. Pencereyi kapatıp açmak anahtarı değiştirmez. İlk etkinleştirmede macOS sistem sesi erişimi
isteyebilir. Ses cihazda anlık işlenir, kaydedilmez. Ses kesilirse anahtarı
kapatın ve Sistem Ayarları > Gizlilik ve Güvenlik bölümündeki sistem sesi
iznini kontrol edin.

## Özel ayarlar

Bantları ve ön kazancı ayarlayın. **Farklı kaydet** ile ad verip **Enter** tuşuna veya **Kaydet** düğmesine basın. **Ayarlarım** menüsünden seçim yaptığınızda kayıtlı mod ve
değerler seçili cihaza uygulanır. Sonraki değişiklikler kaydı etkilemez.
Kaydedilmemiş değişiklikler adın yanında bir noktayla gösterilir.
**Kaydet** seçili ayarı tek tıkla günceller. Yeni bir kopya için **Farklı kaydet** kullanın. Silmek için
menüden **Kayıtlı ayarı sil** seçeneğini kullanın. Kayıtlar Mac’inizde saklanır.

## Cihaz profilleri

- Uygulama, macOS'un bildirdiği çıkışları Core Audio UID değerine göre hatırlar.
  Daha önce görülen cihazların profilleri bağlantı yokken de düzenlenebilir.
- Profil seçmek macOS çıkışını değiştirmez. Yalnızca varsayılan çıkışın ilk
  stereo akışı işlenir. Anahtar açıkken çıkış değişirse yeni profil otomatik yüklenir.
- Yeni çıkışlar düz başlar. Değişiklikler yerel olarak kaydedilir.
  Sıfırla yalnızca seçili profili etkiler.
- Aynı analog jakı paylaşan kulaklıklar macOS'ta aynı UID ile görünüyorsa
  aynı profili kullanır. Çok kanallı ve mono çıkışlar desteklenmez.

## Kaynak kullanımı

Çıkış listesi Core Audio bildirimleriyle güncellenir. Ses işleme kapalıyken
normalde zamanlayıcı çalışmaz. Bildirim kaydı başarısız olursa uygulama
beş saniyede bir çıkışları denetler. Ses işleme açıkken etkin bağlantının
geçerliliği saniyede bir kontrol edilir.

## Geliştirme

`make build` yerel mimari için geçici imzalı `build/MacEqualizer.app` üretir.
`make test` filtre yanıtı, kanal ayrımı ve profil yönetimi testlerini çalıştırır.
Canlı ses testi için düşük sesle bir parça çalın, ön kazancı -6 dB'ye indirin
ve anahtarı açıp kapatarak farkı dinleyin. Farklı ayarlarla iki çıkış
arasında geçiş yaparak profilin değiştiğini doğrulayın.
