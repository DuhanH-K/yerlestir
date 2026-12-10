# YERLEŞTİR — External TestFlight reklam tanılama workflow'u

Yalnız Google demo reklamları. SDK test cihazı hash'i isteğe bağlıdır.
Production birimlerine geçiş CI tarafından reddedilir. Apple API ve signing değişmez.
Bu düzenleme yereldir; push/build/upload yapılmaz.

## Başarılı mevcut build

Kullanıcı bildirimi: 1.0.6 (12) Codemagic'de derlendi ve TestFlight'a yüklendi.
Internal-only export edilmişse bu binary harici gruba sonradan dönüştürülemez.
Harici dağıtım için uygun export ile yeni build gerekir. Burada build başlatılmadı.

## Codemagic panelinde yalnız tanılama workflow'unu düzenle

1. Ayrı tanılama workflow'unu seç; production workflow'u değiştirme.
   İsim önerisi: YERLEŞTİR iOS Ads Diagnostics — External TestFlight.
2. Çalışan iOS Release, Runner scheme, Flutter/Xcode, Apple API ve signing ayarlarını koru.
   `--flavor ios-production` kullanma; projede bu flavor/scheme yok.
3. XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS içindeki `testFlightInternalTestingOnly: true`
   değerini kaldır veya false yap. Başka export seçenekleri varsa koru.
   Yalnız bu seçenek varsa değişkeni `{}` yapabilir ya da tamamen kaldırabilirsin.
4. Distribution → App Store Connect:
   - Enable App Store Connect publishing: AÇIK.
   - Mevcut başarılı Apple API entegrasyonu: aynı kalsın.
   - Submit to TestFlight beta review: AÇIK.
   - Distribute to beta groups: AÇIK.
   - Grup adı BİREBİR: `YERLEŞTİR iPhone Test`.
   - Submit to App Store review: KAPALI.
   - App Store otomatik review/release gönderen devralınmış özel scriptler: KAPALI/yok.
   - Publish even if tests fail: KAPALI.
5. Sadece bu workflow'a `DIAGNOSTIC_SUBMIT_TO_APP_STORE=false` ekle.
   Bu CI niyet kontrolüdür; script paneldeki gerçek checkbox'ı okuyamaz.
   Bu yüzden 4. adım ayrıca elle doğrulanmalıdır.
6. Push/tag/PR/schedule tetiklemeleri kapalı kalsın. Onaylı build'de aynı uygulama için
   eşzamanlı başka iOS upload yapma: API'den numara okumak numara rezervasyonu değildir.

Harici TestFlight için internal-only export koruması kaldırılır. Böyle bir binary teknik
olarak App Store gönderimine de uygun olabilir; bu nedenle otomatik App Store gönderimini
engelleyen gerçek kontrol publishing ayarları ve özel scriptlerin kapalı olmasıdır.
TestFlight Beta Review, herkese açık App Store Review değildir.

## Ortam değişkenleri

| Ad | Değer |
| --- | --- |
| AD_RELEASE_CHANNEL | diagnostic |
| AD_FLUTTER_TARGET | lib/main_ad_diagnostics.dart |
| AD_EXTRA_ARGS | --dart-define-from-file=config/ad-diagnostics.json |
| APP_APPLE_ID | Başarılı 1.0.6 (12) yüklemesinde kullanılan sayısal Apple ID |
| DIAGNOSTIC_VERSION | 1.0.6 hâlâ upload kabul ediyorsa aynı; ASC'de kontrol et |
| ADS_DIAGNOSTIC_PRODUCTION_UNITS | false |
| ADS_TEST_DEVICE_HASH | Boş bırakılabilir |
| DIAGNOSTIC_SUBMIT_TO_APP_STORE | false |
| XCODE_PROJECT_CUSTOM_EXPORT_OPTIONS | {} veya internal-only false; diğer seçenekleri koru |

Mevcut APP_STORE_CONNECT_KEY_IDENTIFIER, APP_STORE_CONNECT_ISSUER_ID,
APP_STORE_CONNECT_PRIVATE_KEY erişimini aynen koru; repoya anahtar ekleme.
Kullanıcı bildirimi son build 12 olsa da hazırlık script'i Apple'daki TÜM sürümleri
tekrar sorgular, max(Apple build, yerel Runner build) + 1 seçer. Apple hâlâ 12 döndürürse
13 seçilir; daha yüksek build varsa onun üzerine çıkar. API hatasında sayı tahmin etmez.
Marketing version otomatik tahmin edilmez; DIAGNOSTIC_VERSION ASC ile uyumlu olmalıdır.

## Aynı pre-build ve build adımları

Pre-build:

```sh
set -eu
cd "$CM_BUILD_DIR"
sh ci/check-ad-distribution.sh
python3 ci/prepare-ios-ad-diagnostics.py
```

Build additional arguments:

```text
--target=lib/main_ad_diagnostics.dart --dart-define-from-file=.codemagic-ad-diagnostics/defines.json --build-name=$YERLESTIR_DIAGNOSTIC_VERSION --build-number=$YERLESTIR_DIAGNOSTIC_BUILD_NUMBER
```

Geçici JSON, config/ad-diagnostics.json temel alınarak oluşturulur; boş hash kabul edilir.
Production-unit true her durumda hazırlık aşamasında reddedilir.
Runner sürümü yalnız CI checkout'unda güncellenir; Android/pubspec/signing değişmez.

Build sonrası, publishing ÖNCESİ:

```sh
set -eu
cd "$CM_BUILD_DIR"
python3 ci/verify-ios-ad-diagnostics.py
```

Script archive bundle/version/build/AdMob App ID'yi ve external-TestFlight export
uygunluğunu kontrol eder. Eski internal-only expected.json hazırlığı kabul edilmez.
Export options varsayılan yolu ~/export_options.plist. Çalışan workflow farklı yol
kullanıyorsa DIAGNOSTIC_EXPORT_OPTIONS_PATH gerçek export dosyasını göstermeli.

## App Store Connect / aile testi

Yeni build işlendiğinde TestFlight → External Testing → YERLEŞTİR iPhone Test grubunu aç.
Codemagic post-processing build'i eklemezse yeni build'i gruba elle ekle.
Gerekli beta test bilgileri, What to Test, iletişim bilgileri ve export compliance
cevaplarını tamamla. Apple Beta Review/onay gerekebilir; onaydan önce harici test
başlamış sayılmaz. Internal-only 12 numaralı build'i bu gruba eklemeye çalışma.
Aile üyeleri TestFlight daveti üzerinden yükler. Demo reklam testi için SDK hash veya
ATT'ye izin verme zorunluluğu yoktur; UMP'nin reklam isteği uygunluğu kontrolü korunur.
Ayarlar → Reklam tanılama ile banner/interstitial/rewarded test edilir.
Hash olmadan Inspector açılmayabilir; bu, demo reklamların test edilmesini engellemez.

## Sınırlar ve korumalar

Bu değişiklik gerçek Codemagic publishing checkbox'larını değiştirmez ve Apple hesabına
gönderim yapmaz. İstenen panel ayarları yukarıdadır. Herkese açık release için production
workflow'u kullanılmalıdır; tanılama artifact'ı seçilmemelidir.

Kaynaklar:
- https://docs.codemagic.io/flutter-publishing/publishing-to-app-store/
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/
- https://github.com/codemagic-ci-cd/cli-tools/blob/master/docs/app-store-connect/get-latest-build-number.md
