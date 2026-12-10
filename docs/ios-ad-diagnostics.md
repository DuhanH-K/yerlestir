> İlk TestFlight testi: yalnız Google demo reklamları. SDK test cihazı hash'i zorunlu değil; boş bırakılabilir. Production birimlerine geçiş bu workflow'da kapalıdır. Aşağıdaki gerçek birim yöntemi yalnız gelecekte ayrıca onaylanacak çalışma içindir; mevcut CI scripti true değerini reddeder.

# iOS ATT ve reklam tanılama

Bu değişiklik mevcut UMP/reklam sıklığı, kayıtlar, oyun ödülleri ve production reklam kimliklerini korur.
Version/build değiştirilmedi. Build/push/upload yapılmadı.

## ATT / UMP

Akış: UMP update → gerekiyorsa consent formu → canRequestAds → ATT → Mobile Ads initialize.
Native ATT isteği yalnız uygulama aktifken ve durum notDetermined ise yapılır.
UMP IDFA mesajı zaten ATT istemişse ikinci sistem istemi gösterilmez. Denied/restricted,
reklam SDK'sını durdurmaz; UMP'nin canRequestAds=false sonucu ise reklam isteğini engeller.
ATT, GDPR onayının yerine geçmez. İzin karşılığında oyun ödülü verilmez.

AdMob → Privacy & messaging altında doğru iOS App ID için IDFA açıklama mesajını hazırlayıp
yayımlayın; GDPR mesajının yayın durumunu ve bölge ayarlarını da kontrol edin.
UMP açıklaması isteğe bağlıdır: yayımlanmasa da native ATT fallback'i sistem izin penceresini ister.
Hem ayrı manuel ön izin popup'ı hem UMP popup'ı eklemeyin. Sistem izni bir kez sorulur;
denial sonrasında tekrar istemeye zorlamayın. Veri silme/kaldırma gerekmez.

## Production ile ayrım

Normal giriş `lib/main.dart`: tanılama kapalıdır. Sadece dart-define vermek paneli açamaz.
Tanılama girişi `lib/main_ad_diagnostics.dart`: iki açık dağıtım define'ı olmadan başlatılmaz.
Bu giriş release dahil her modda demo birimlerle başlar. İsteğe bağlı gerçek birimler için
SDK hash + başarılı Inspector doğrulaması zorunludur; ayrıntı: codemagic-ios-ad-diagnostics.md.
Tanılama da gerçek UMP/ATT akışından geçer; izin atlatmaz.
TestFlight'ın kendisi otomatik test modu sağlamaz.

## Codemagic UI: ayrı workflow kopyası

Mevcut production workflow'u değiştirmeden ayrı `iOS Ad Diagnostics / TestFlight` workflow'u
oluşturun. Mevcut sertifika/provisioning ve App Store Connect bağlantısını kullanın.
Repoya codemagic.yaml eklenmedi; signing bilgisi uydurulmadı.

Tanılama workflow ortam değerleri:

```
AD_RELEASE_CHANNEL=diagnostic
AD_FLUTTER_TARGET=lib/main_ad_diagnostics.dart
AD_EXTRA_ARGS=--dart-define-from-file=config/ad-diagnostics.json
```

Pre-build adımı: `sh ci/check-ad-distribution.sh`.
Flutter build additional arguments alanında aynı hedef/argümanları kullanın:

```
--target lib/main_ad_diagnostics.dart --dart-define-from-file=config/ad-diagnostics.json
```

Inspector için SDK'nın cihaz konsolunda önerdiği **32 haneli test-device hash** değerini
Codemagic'de `ADS_TEST_DEVICE_HASH` ortam değişkenine koyun ve build argümanlarına
`--dart-define=ADS_TEST_DEVICE_HASH=$ADS_TEST_DEVICE_HASH` ekleyin (değişkeni genişleten
shell/custom build adımında). UI alanı shell genişletmiyorsa ortam değişkeninin genişlediğini
sağlayan build adımını kullanın; literal `$ADS_TEST_DEVICE_HASH` göndermeyin.
Hash uygulama binary'sinde yer alır; bir sunucu şifresi değildir, yine de gereksiz paylaşmayın.
Ham IDFA genellikle tireli UUID'dir; bu alan kabul etmez. Tireleri silip IDFA'yı hash gibi
kullanmayın. UMP debug cihaz kimliği ve Google Ads/Analytics kimlikleri de bu alan değildir.
Hash yoksa demo reklam testi yapılabilir, Inspector cihaz kaydına bağlı hata gösterebilir.
İlk SDK hash'ini edinmek için fiziksel cihazın SDK konsol çıktısı gerekir; Windows'ta
görünmüyorsa güvenilir bir Mac/uzak Mac ile cihaz logu alın veya doğrulanmış AdMob paneli
test cihazı kaydını kullanın. Build sunucusu tek başına bağlı olmayan iPhone logunu göremez.

Publishing: yalnız TestFlight test grubu; App Store review/otomatik production release kapalı.
Build numarası App Store Connect'teki en son yüklemeden yüksek olmalı; mevcut değeri
kontrol ederek seçin. Bu görev sürüm/build artırmadı. Version override gerekiyorsa
Runner'ın MARKETING_VERSION/CURRENT_PROJECT_VERSION ayarlarını da dikkate alın.

Production workflow: hedef `lib/main.dart`, diagnostic define/hash/config yok.
İsteğe bağlı aynı preflight'i production ortamında çalıştırın. Script yalnız kendi
AD_FLUTTER_TARGET/AD_EXTRA_ARGS değerlerini doğrular; Codemagic build alanlarının bunlarla
aynı olması gerekir. Gerçek IPA/komut satırını build sonrasında ayrıca kontrol edin.
Tanılama workflow'u artık harici TestFlight grubunu destekler. Export ayarında
`testFlightInternalTestingOnly` kaldırılmalı veya boolean false olmalı; true reddedilir.
Submit to TestFlight beta review açık olabilir; Submit to App Store review ve tüm
production otomatik gönderim scriptleri kapalı kalmalı. Harici teste uygun binary,
internal-only teknik kısıtlamasını taşımaz; App Store gönderimini kapalı tutmak
Codemagic publishing ayarının sorumluluğudur. `DIAGNOSTIC_SUBMIT_TO_APP_STORE=false`
CI niyet kontrolüdür; panel checkbox'ını API ile okumaz. Ayrıntı:
codemagic-ios-ad-diagnostics.md. Normal production girişinde panel kapalıdır.

## Telefonda test

Ayarlar → Reklam tanılama • TEST. Önce consent/ATT durumunu yenileyin.
Banner anahtarı ile banner'ı açın. Interstitial ve rewarded için ayrı Yükle/Göster
butonlarını kullanın. Test ödülü yalnız panelde bildirilir; altın/hamle/süre değişmez.
Manuel gösterimler doğal oyun arası reklam sayacını değiştirmez. Doğal oyunu test etmek
için panelden çıkıp oynayın; min 3 hamle, 2 uygun tur, 90 saniye ve rewarded sonrası
30 saniye korunmuştur. Inspector hatası da panelde görünür.

Sayaçlar Dart yükleme denemelerini ölçer; AdMob ağ istek sayısının tam karşılığı değildir.
SDK otomatik banner yenilemesinin her iç isteği load_start olarak gözlenemez.
ad_showed ve impression ayrı olaylardır. Son 80 olay ve format başına son ResponseInfo
bellekte tutulur; persist/upload yok. SDK kendi olağan ağ trafiğini yapmaya devam eder.
ResponseInfo cihaz kimliği toplamak için kullanılmaz; destek paylaşımında response ID'lerini
gerektiği ölçüde paylaşın. Tanılama ekranını/background/deny/restricted/offline/retry ve
rewarded erken kapatma/tamamlama durumlarını fiziksel iPhone'da test edin.

## App Store gizlilik beyanı

App Privacy cevaplarını gerçek Google Mobile Ads ve Firebase Analytics kullanımına göre
güncelleyin: Device ID/identifiers, advertising data, usage/product interactions,
diagnostics, SDK'nın IP kaynaklı coarse location kullanımı ve amaçları gözden geçirilmeli.
Takip/personalized ads kullanılıyorsa ilgili verilerin tracking kullanımını doğru beyan edin.
ATT reddini fingerprinting veya başka kimlikle aşmayın. IDFA izni bütün veri kullanımını
otomatik olarak onaylamaz. Firebase otomatik toplaması bu görevde değiştirilmedi.
Gizlilik politikası, UMP mesajları ve App Store beyanları tutarlı olmalı.
Derlenmiş iOS archive'ın privacy report/SDK privacy manifest birleşimi Codemagic/Mac'te
kontrol edilmeli. Windows analyze/test bu native doğrulamayı sağlamaz.

Resmi kaynaklar:
- https://developers.google.com/admob/flutter/privacy/idfa
- https://developers.google.com/admob/flutter/test-ads
- https://developers.google.com/admob/flutter/ad-inspector/launch-ad-inspector
- https://developers.google.com/admob/ios/privacy/data-disclosure
- https://developer.apple.com/app-store/app-privacy-details/

Bu belgedeki temel workflow örneği yerine tam hazırlık/numaralandırma ve doğrulama için `codemagic-ios-ad-diagnostics.md` adımlarını kullanın.
