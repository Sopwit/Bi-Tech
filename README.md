# Bi-Tech

Çevrim dışı bilgi ve acil durum başvuru asistanı. Aşamalar [ROADMAP.md](ROADMAP.md) dosyasındadır.

## iOS geliştirme

Projede minimum iOS 17.0, `com.sopwit.BiTech` bundle kimliği, paylaşılan **BiTech** şeması ve otomatik imzalama yapılandırılmıştır. Xcode ve FTS5 destekli Python 3.11 veya üstü gerekir.

```sh
python3 tools/install_llama.py
python3 tools/build_db.py
python3 tools/evaluate_retrieval.py
open BiTech.xcodeproj
```

İlk komut sabitlenmiş llama.cpp b9180 XCFramework paketini resmî dağıtımdan edinir, SHA-256 değerini doğrular ve `Vendor` dizinine yerleştirir. Bu Mac için Apple Team, Git dışında tutulan `BiTech/Signing.local.xcconfig` dosyasından yüklenir. Başka bir Mac’te yerel dosyaya `DEVELOPMENT_TEAM` ekleyin veya Xcode’un **Signing & Capabilities** bölümünden kendi takımınızı seçin. [llama.cpp b9180](https://github.com/ggml-org/llama.cpp/releases/tag/b9180)

## Yerel kütüphane ve model

Kütüphane, uygulamayla gelen `knowledge.db` içinde dokuz ana kategoriye ayrılmış 595 yazı, 718 pasaj, 681 FTS5 indeksli pasaj ve 8 resmî kurum bağlantısı içerir. Toplam 603 kayıt ve 574 kaynak vardır. Hikâyeler ve Okuma rafında 11 özgün Türkçe tam metin bulunur. Bu metinler ayrı okuyucuda çevrimdışı açılır ve RAG indeksinden hariç tutulur. Uygulama cihazdaki salt okunur paketi arar. Kaynak baskıları, bölüm numaraları ve lisans bilgisi [içerik manifestinde](tools/KNOWLEDGE-SOURCES.md).

Ayarlar'da **Qwen3 1.7B Q4_K_M** GGUF dosyasını seçin (önceki Qwen3 0.6B Q4_K_M dosyası da geriye dönük uyumluluk için desteklenir). Önerilen dağıtımın SHA-256 değeri önceden doldurulur. [Q4_K_M dosyası](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/blob/main/Qwen3-1.7B-Q4_K_M.gguf) Model paketi uygulamaya gömülmez. Asistan FTS5 ile aday pasajları bulur. Qwen3, doğrulanmış CC BY-SA 4.0 pasajlarına dayanarak kendi Türkçe cümlelerini üretir. Her iddia için kaynak kimliği ve sayılar denetlenir, ardından yerel model ayrı bir geçişte iddia desteğini değerlendirir. Yanıtta kaynak bağlantısı ve dayanak pasajı gösterilir. Kaynak yetersizse model çağrılmadan durum mesajı gösterilir. Kritik ve belirsiz yüksek riskli sorgular modele gönderilmeden `SafetyRouter` ile yönlendirilir. Cihaz bölgesine uyan uzman onaylı acil kart varsa Asistan kartı gösterir; yoksa güvenli acil yardım yönlendirmesi verilir. Resmî kurum dizini bağlantıları çevrimiçi açılır. [Qwen3 1.7B GGUF model kartı](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF)

MediaWiki aday edinimi ve editoryal yayın adımları [içerik manifestinde](tools/KNOWLEDGE-SOURCES.md). Cihaz doğrulaması ve sürüm kanıtları [teslim kaydında](docs/ios-release.md) takip edilir.

Model kopyalama adımları ve yerel imzalama durumu [iPhone 13 hazırlığında](docs/iphone-13-setup.md).

## Depo yapısı

- `BiTech/` — SwiftUI iOS uygulaması
- `BiTechTests/` — SafetyRouter, RAGEngine ve KnowledgeStore XCTest regresyonları
- `BiTech.xcodeproj/` — paylaşılan **BiTech** şeması ve Xcode projesi
- `apps/cli/` — C++20 çevrim dışı CLI
- `tools/` — bilgi paketi üretimi, MediaWiki aday edinimi ve llama.cpp kurulumu
- `docs/` — sürüm kaydı, cihaz kurulumu ve mimari kararlar

`models/`, `Vendor/`, `build/` ve üretilen `BiTech/knowledge.db` dosyası Git dışında tutulur; ilgili komutlarla yeniden üretilir. 53 etiketli arama senaryosu `tools/evaluate_retrieval.py` ile değerlendirilir. iOS regresyonları paylaşılan **BiTech** şemasının `BiTechTests` hedefinde çalışır.

## Çevrim dışı CLI

```sh
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

Release derlemesi için `debug` yerine `release` presetini kullanın. CLI; `--help`, `--version` ve `doctor` komutlarını destekler.

## Lisans

Uygulama kodu [GNU GPL v3.0](LICENSE) ile lisanslanır. Bilgi paketi, Vikipedi metinleri ve kütüphane görsellerinin kaynak bazlı lisans ve atıf bilgileri [içerik manifestinde](tools/KNOWLEDGE-SOURCES.md) ve uygulamadaki **Lisanslar** ekranında yer alır.
