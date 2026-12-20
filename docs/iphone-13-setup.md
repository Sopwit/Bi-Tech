# iPhone 13 Kurulum ve Model Aktarımı

Bu rehber Bi-Tech iOS prototipini (`com.sopwit.BiTech`) fiziksel bir iPhone 13 cihazına imzalayıp kurma ve `Qwen3 1.7B Q4_K_M` modelini cihaza aktarma adımlarını içerir.

## 1. İmzalama ve cihaz hazırlığı

1. iPhone'da **Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu** seçeneğini açın ve cihazı yeniden başlatın.
2. Cihazı Mac'e bağlayıp eşleştirin; Xcode'da **BiTech** şeması hedefi olarak iPhone 13'ün göründüğünü doğrulayın.
3. Yerel Apple Team kimliğini Git dışında tutulan `BiTech/Signing.local.xcconfig` dosyasına ekleyin (veya Xcode **Signing & Capabilities** bölümünden seçin).
4. İlk kurulumdan sonra iPhone'da **Ayarlar → Genel → VPN ve Aygıt Yönetimi** altında geliştirici sertifikasına güvenin.

## 2. Derleme ve kurulum

```sh
python3 tools/install_llama.py
python3 tools/build_db.py
xcodebuild -project BiTech.xcodeproj -scheme BiTech -configuration Debug \
  -destination 'id=<DEVICE_UDID>' -derivedDataPath build/DerivedData \
  -allowProvisioningUpdates build
xcrun devicectl device install app --device <DEVICE_UDID> \
  build/DerivedData/Build/Products/Debug-iphoneos/BiTech.app
```

Referans cihaz: iPhone 13 (iOS 27.3).

## 3. Model dosyasını aktarma

Önerilen model:
- Dosya: `Qwen3-1.7B-Q4_K_M.gguf`
- Boyut: `1.107.409.472` bayt (~1,03 GiB)
- SHA-256: `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897`

### Yöntem A: Dosyalar / AirDrop (önerilen kullanıcı akışı)

1. Doğrulanmış GGUF dosyasını AirDrop veya Finder ile iPhone'un **Dosyalar → iPhone'umda** konumuna kopyalayın.
2. Aktarım sırasında geçici kopya oluşturulacağı için cihazda en az **~2,2 GB** boş alan bırakın.
3. Uygulamada **Ayarlar → Yerel model → GGUF model dosyası seç** ile dosyayı seçin. SHA-256 değeri önceden dolduruludur.
4. Kurulum sonrasında istediğiniz zaman **Ayarlar → Yerel model → Doğrula** ile dosyanın bütünlüğünü yeniden kontrol edebilirsiniz.

### Yöntem B: USB üzerinden doğrudan kapsayıcıya kopyalama (geliştirici)

Dosyayı doğrudan uygulama kapsayıcısındaki şu yola kopyalayabilirsiniz:

```text
Library/Application Support/BiTech/Models/active.gguf
```

## 4. Çevrim dışı doğrulama

1. Uçak modunu açın, Wi-Fi ve Bluetooth'u kapatın, Mac kablosunu çıkarın.
2. Uygulamayı tamamen kapatıp yeniden açın.
3. **Ana Sayfa** → kütüphane araması ve makale/görsel açılışını kontrol edin.
4. **Asistan** → düşük riskli bir soruda canlı model yanıtını ve bir afet/acil soruda model çağrılmadan güvenli yönlendirmeyi doğrulayın.
5. **Acil Bilgi** → bölgesel acil arama numarasını ve resmî kurum bağlantıları etiketlerini kontrol edin.
