# iPhone 13 hazırlığı

Xcode projesinde otomatik imzalama, `com.sopwit.BiTech` ve yerel Apple Team hazır. iOS 27.3 çalıştıran iPhone 13 Mac'e bağlandı ve CoreDevice eşleştirmesi tamamlandı. Geliştirici Modu açık, cihaz geliştirici hizmetleri etkin ve iPhone 13 Xcode’da BiTech çalıştırma hedefi olarak listeleniyor. Xcode otomatik provisioning ile imzalı Debug derlemesi oluşturdu ve Bi-Tech cihazda `com.sopwit.BiTech` olarak kurulu. Güncel sürüm 0.0.1 (build 9). Geliştirici sertifikası için güven onayını kullanıcı iPhone’dan tamamladı. [Apple cihaz kurulumu](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices), [Geliştirici Modu](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)

## Cihazdaki model

Qwen3 0.6B Q4_K_M, USB üzerinden doğrudan Bi-Tech veri kapsayıcısındaki `Library/Application Support/BiTech/Models/active.gguf` yoluna kopyalandı. Uygulama yerel modeli bu konumdan okur.

## Dosyalar ile alternatif aktarım

1. [Doğrulanmış GGUF dosyası](../models/Qwen_Qwen3-0.6B-Q4_K_M.gguf) Mac'te `models` dizininde hazır. Dosyayı AirDrop ile iPhone'a gönder ve gerekiyorsa Dosyalar'da **iPhone'umda** altında kaydet. Önceden hazırlanmış bir Dosyalar klasörü de kullanılabilir. [Apple AirDrop kılavuzu](https://support.apple.com/guide/mac-help/use-airdrop-to-send-items-to-nearby-devices-mh35868/mac)
2. Dosyalar'da dosyanın cihazda olduğunu doğrula. Bi-Tech aktarım sırasında ayrı bir yerel kopya oluşturacağı için iki dosyaya yetecek boş alan bırak.
3. Bi-Tech cihaza kurulduğunda **Ayarlar → Yerel model → GGUF dosyasını seç** adımından dosyayı aç. Beklenen SHA-256 uygulamada önceden doldurulur. Boyut 484.220.320 bayt, SHA-256 `9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14`.

Kurulum sırasında uygulama başlatılmadı ve test çalıştırılmadı.
