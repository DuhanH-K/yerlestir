> İlk TestFlight testi: yalnız Google demo reklamları. SDK test cihazı hash'i zorunlu değil; boş bırakılabilir. Production birimlerine geçiş bu workflow'da kapalıdır. Aşağıdaki gerçek birim yöntemi yalnız gelecekte ayrıca onaylanacak çalışma içindir; mevcut CI scripti true değerini reddeder.

# YERLEŞTİR — ayrı Codemagic UI / Internal TestFlight workflow'u

Hazırlık yereldir. Hesaptaki workflow veya son Apple build numarası bu ortamda
doğrulanmadı. Push/build/upload yapılmadı. Production workflow ve signing korunur.
Repoya codemagic.yaml koymayın; mevcut UI workflow'unu YAML'a taşımak gerekmiyor.

## 1. Ayrı workflow

Codemagic → YERLEŞTİR → App settings → sağdaki Workflow settings → Duplicate workflow.
Ad: **YERLEŞTİR iOS Ads Diagnostics — Internal TestFlight**.
Production'a geri dönüp düzenleme yapmayın. Kopyada:

- Yalnız iOS; Release; aynı başarılı Flutter/Xcode sürümleri ve aynı signing entegrasyonu.
- Push/tag/PR/schedule otomatik tetiklemeleri kapalı; yalnız elle başlatma.
- Tüm iOS upload workflow'ları arasında aynı anda tek build çalıştırın; Apple'dan numara
  sorgulama bir rezervasyon değildir. Aynı anda başka yükleme yapılırsa çakışma olabilir.
- App Store dağıtım sertifikası/provisioning seçimi mevcut başarılı ayarların aynısı.
  TestFlight için Ad Hoc/Development imzalama veya cihaz UDID kaydı gerekmiyor.

## 2. Yalnız bu workflow'a ait ortam değişkenleri

| Ad | Değer / nereden alınır |
| --- | --- |
| AD_RELEASE_CHANNEL | diagnostic |
| AD_FLUTTER_TARGET | lib/main_ad_diagnostics.dart |
| AD_EXTRA_ARGS | --dart-define-from-file=config/ad-diagnostics.json |
| APP_APPLE_ID | App Store Connect → YERLEŞTİR → App Information → sayısal Apple ID; Bundle ID değil |
| DIAGNOSTIC_VERSION | ASC'de kontrol edilen, upload kabul eden yeni marketing version; burada tahmin edilmedi |
| XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS | {"testFlightInternalTestingOnly": true} |
| ADS_TEST_DEVICE_HASH | İsteğe bağlı SDK'nın verdiği 32 haneli hash; Inspector için önerilir |
| ADS_DIAGNOSTIC_PRODUCTION_UNITS | false — ilk test için zorunlu; true hazırlık scriptinde reddedilir |

Apple API kimlik bilgileri mevcut Codemagic entegrasyonundan kullanılmalı. UI workflow'unda
CLI'ya aktarılmıyorsa yalnız bu workflow'a bağlı secret gruba şu değişkenleri tanımlayın:
APP_STORE_CONNECT_KEY_IDENTIFIER, APP_STORE_CONNECT_ISSUER_ID,
APP_STORE_CONNECT_PRIVATE_KEY. Değerleri repoya veya chat'e yapıştırmayın.
Var olan anahtarları silmeyin/yeniden üretmeyin.

SDK hash'i, ham IDFA veya Apple ID değildir. Tireleri silinmiş IDFA da hash yerine geçmez.
Hash görünümü tek başına doğru cihazı kanıtlamaz. Başarılı Inspector açılışı ayrıca aranır.
Tanılama için önce demo modunda başlayın. Mac yokken SDK logunu edinemiyorsanız AdMob'da
yalnız bu ayrı test sürümü için Test apps/app-level test mode ve Inspector hareketini
ayarlamak alternatif olabilir; yayındaki sürümü bu kapsama almayın. Panelde test modunun
gerçekten uygulandığını doğrulayın. Gerçek birimlere geçişte bu uygulama ayrıca SDK hash ister.

## 3. Pre-build script

Kopya workflow'un pre-build adımına:

```sh
set -eu
cd "$CM_BUILD_DIR"
sh ci/check-ad-distribution.sh
python3 ci/prepare-ios-ad-diagnostics.py
```

Hazırlık script'i yalnız Apple'dan okur ve geçici CI checkout'unu düzenler:

- `app-store-connect get-latest-build-number "$APP_APPLE_ID" --platform IOS --all-versions --silent`
  ile App Store/TestFlight tüm sürümlerdeki en yüksek build'i alır.
- `max(Apple build, yerel Runner build) + 1` seçer; mevcut repo build'i 11'dir.
- API erişimi, pozitif tam sayı cevabı veya gerekli CLI desteği yoksa DURUR. 12'ye
  veya başka bir değere sessizce geri dönmez. Sonucu şu an sorgulayamadığımız için kesin
  numara raporlanmış değildir. Örnek: API 14 ve yerel 11 ise sonuç 15 olur.
- Runner Debug/Profile/Release marketing/build değerlerini yalnız CI checkout'unda
  ayarlar. pubspec, Android, RunnerTests ve signing ayarları değişmez.
- `config/ad-diagnostics.json` üzerine cihaz/mod değerlerini ekleyerek ignore edilen
  `.codemagic-ad-diagnostics/defines.json` oluşturur. Hash'i konsola basmaz.
- CM_ENV'ye hesaplanan version/build'i sonraki adımlar için yazar.

CLI sürümü `--all-versions` desteklemiyorsa hata verir; doğrulanmamış eski komuta geçmeyin.
Codemagic araç sürümünü güncelleyin veya destekle doğrulayın. Marketing version için
DIAGNOSTIC_VERSION değerini ASC'den kontrol edin; kapatılmış eski sürüm trenini kullanmayın.

## 4. Build alanı

Entry point varsa `lib/main_ad_diagnostics.dart`; Build additional arguments:

```text
--target=lib/main_ad_diagnostics.dart --dart-define-from-file=.codemagic-ad-diagnostics/defines.json --build-name=$YERLESTIR_DIAGNOSTIC_VERSION --build-number=$YERLESTIR_DIAGNOSTIC_BUILD_NUMBER
```

Bu değerler CI pre-build'de hazırlanır. CI script hedef dosyası sabit alanla tutarlı olmalı.
Workflow editor bu ortam değerlerini genişletmiyorsa build'e başlamadan düzeltin; literal
`$YERLESTIR_...` kullanmayın. Runner proje değerleri de aynı sayıya ayarlanır ve aşağıdaki
archive kontrolü uyuşmazlıkta yayınlamayı durdurur.

Testler/analyze açık; **Publish even if tests fail kapalı**.
Bu belgede build komutu çalıştırılmaz; workflow ileride onaylı build sırasında kullanır.

## 5. Post-build / publishing öncesi kontrol

```sh
set -eu
cd "$CM_BUILD_DIR"
python3 ci/verify-ios-ad-diagnostics.py
```

Bu adım App Store Connect publish işleminden ÖNCE, hata workflow'u durduracak şekilde
yerleştirilmeli; post-publish alanına konmamalı. Gerçek `.xcarchive` içindeki bundle ID,
version/build ve iOS AdMob App ID'yi, ayrıca export options içindeki internal-only
değerini doğrular. Varsayılan export options yolu `~/export_options.plist`.
Workflow farklı yol üretiyorsa DIAGNOSTIC_EXPORT_OPTIONS_PATH ile GERÇEK kullanılan
dosyayı verin; yapay bir kontrol plist'i üretmeyin. Archive farklı yerdeyse script'i
gerçek yoluna göre düzenleyin; kontrolü kaldırmayın.

## 6. Distribution → App Store Connect

- Mevcut doğru Apple API entegrasyonu seçili.
- Enable App Store Connect publishing AÇIK (bu, tek başına App Store yayını değildir).
- **Submit to App Store review KAPALI**; App Store otomatik release/production submit
  içeren devralınmış özel scriptler bu kopyadan kaldırılmış olmalı.
- **Submit to TestFlight beta review KAPALI** (önerilen akış internal tester içindir).
- XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS internal-only true ZORUNLU.
- ASC'de ayrı bir internal tester grubu oluşturun. TestFlight → bu build → internal
  gruba elle ekleyin veya varsa kopyadaki internal grup dağıtımını kullanın.
  External test/beta review bu korumalı build ile amaçlanmıyor.

Internal-only export ile bu build müşterilere App Store dağıtımına seçilemez. Bu koruma
runtime flag'den güçlüdür. Mac/iOS export gerçekliği ancak onaylı bulut build'inden
sonra doğrulanabilir; hesapta ayarların açıldığı henüz iddia edilmiyor.

## 7. Gerçek production reklam birimleriyle güvenli test

Default false: uygulama/panel Google demo birimleriyle çalışır.
Opsiyonel true + doğru SDK hash: uygulama yine DEMO ile başlar. İlk reklam isteğinden
önce SDK RequestConfiguration.testDeviceIds kaydı yapılır. Ayarlar → Tanılama →
Ad Inspector aç düğmesiyle açın/kapatın. SDK hata döndürürse gerçek kimliklere GEÇMEZ.
Başarılı Inspector kapanışı sonrası birim modu gerçek iOS kimlikleri olur:

- Banner: ca-app-pub-4879558726064660/7172448351
- Interstitial: ca-app-pub-4879558726064660/5643744260
- Rewarded: ca-app-pub-4879558726064660/2850059969

Eski demo cache ve banner temizlenir. Yeniden Yükle/Göster ile SDK-recognized test
cihazında gerçek birimlerin test yanıtlarını inceleyin. App yeniden açılırsa doğrulama
yeniden gerekir. Normal production girişinde bu bayraklar paneli açamaz.
Google test etiketi ve Inspector request log'unu kontrol edin; test modu doğrulanmamış
reklama tıklamayın. Mediation eklenirse her üçüncü taraf ağının test modu ayrıca gerekir.
Inspector out-of-context Request test ad ile birimleri de inceleyebilirsiniz; bunun
uygulama içi banner boyutu/ödül akışını tek başına doğrulamadığını unutmayın.

## 8. Şu an yapılmayanlar

- Hesapta workflow kopyası kaydedilmedi; Apple son build'i doğrulanamadı.
- Repo push edilmedi, cloud build başlatılmadı, App Store gönderimi yapılmadı.
- Bu yerel dosyalar onaylı commit/push ile GitHub'a gitmeden Codemagic bunları kullanamaz.
- SDK hash'in doğru iPhone'a aitliği/Inspector'ın gerçekten açılması fiziksel cihazda
  doğrulanmalı. Unit/widget testler native SDK doğrulaması yerine geçmez.

Resmi kaynaklar:
- https://docs.codemagic.io/getting-started/creating-workflows/
- https://docs.codemagic.io/flutter-publishing/publishing-to-app-store/
- https://docs.codemagic.io/knowledge-codemagic/build-versioning/
- https://github.com/codemagic-ci-cd/cli-tools/blob/master/docs/app-store-connect/get-latest-build-number.md
- https://developers.google.com/admob/flutter/ad-inspector/launch-ad-inspector
- https://developers.google.com/admob/flutter/ad-inspector/test-ad-units
