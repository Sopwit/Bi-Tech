# Bi-Tech

Çevrim dışı bilgi ve acil durum başvuru asistanı. Aşamalar [ROADMAP.md](ROADMAP.md) dosyasındadır.

## iOS geliştirme

Projede minimum iOS 17.0, `com.sopwit.BiTech` bundle kimliği, paylaşılan **BiTech** şeması ve otomatik imzalama yapılandırılmıştır. Xcode ve FTS5 destekli Python 3.11 veya üstü gerekir.

```sh
python3 tools/install_llama.py
python3 tools/build_db.py
open BiTech.xcodeproj
```

İlk komut sabitlenmiş llama.cpp b9180 XCFramework paketini resmî dağıtımdan edinir, SHA-256 değerini doğrular ve `Vendor` dizinine yerleştirir. Bu Mac için Apple Team, Git dışında tutulan `BiTech/Signing.local.xcconfig` dosyasından yüklenir. Başka bir Mac’te yerel dosyaya `DEVELOPMENT_TEAM` ekleyin veya Xcode’un **Signing & Capabilities** bölümünden kendi takımınızı seçin. [llama.cpp b9180](https://github.com/ggml-org/llama.cpp/releases/tag/b9180)

## Yerel kütüphane ve model

Kütüphane, uygulamayla gelen `knowledge.db` içinde sekiz ana kategoriye ayrılmış 21 konu yazısı ve 8 resmî kurum bağlantısı içerir. Uygulama kaynak edinimi yapmadan cihazdaki salt okunur paketi arar. Kaynak baskıları, bölüm numaraları ve lisans bilgisi [içerik manifestinde](tools/KNOWLEDGE-SOURCES.md).

Ayarlar'da Qwen3 0.6B Q4_K_M GGUF dosyasını seçin. Önerilen dağıtımın SHA-256 değeri önceden doldurulur. [Q4_K_M dosyası](https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/blob/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf) Model paketi uygulamaya gömülmez. Asistan FTS5 ile genel bilgi yazılarından aday pasajları bulur. Resmî kurum kaynak dizini Kütüphane’de ayrı etiketle görünür ve sayfayı açmak internet erişimi gerektirir. Qwen3 en fazla iki aday seçer. Uygulama her özet cümlesini yerel pasajdan aynen alır, pasaj kimliği ve SHA-256 üzerinden doğrular ve bölüm atfıyla gösterir. Model veya doğrulanabilir özet yoksa FTS5 pasajları gösterilir. [Qwen3 0.6B GGUF model kartı](https://huggingface.co/Qwen/Qwen3-0.6B-GGUF)

MediaWiki aday edinimi ve editoryal yayın adımları [içerik manifestinde](tools/KNOWLEDGE-SOURCES.md). Cihaz doğrulaması ve sürüm kanıtları [teslim kaydında](docs/ios-release.md) takip edilir.

Model kopyalama adımları ve yerel imzalama durumu [iPhone 13 hazırlığında](docs/iphone-13-setup.md).

## Depo yapısı

- `BiTech/` — SwiftUI iOS uygulaması
- `BiTech.xcodeproj/` — paylaşılan **BiTech** şeması ve Xcode projesi
- `apps/cli/` — C++20 çevrim dışı CLI
- `tools/` — bilgi paketi üretimi, MediaWiki aday edinimi ve llama.cpp kurulumu
- `docs/` — sürüm kaydı, cihaz kurulumu ve mimari kararlar

`models/`, `Vendor/`, `build/` ve üretilen `BiTech/knowledge.db` dosyası Git dışında tutulur; ilgili komutlarla yeniden üretilir.

## Çevrim dışı CLI

```sh
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

Release derlemesi için `debug` yerine `release` presetini kullanın. CLI; `--help`, `--version` ve `doctor` komutlarını destekler.
