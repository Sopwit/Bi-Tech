# Bi-Tech

**Çevrim dışı Türkçe bilgi kütüphanesi, okuma rafı ve cihaz içi yapay zekâ asistanı.**

Bi-Tech, internet bağlantısının olmadığı koşullarda (uçak modu, kırsal/doğa ortamı, afet sonrası altyapı kesintileri) güvenilir Türkçe bilgiye hızla ulaşmak için geliştirilmiş bir iOS uygulaması ve C++20 yardımcı CLI projesidir. Tüm arama, okuma ve yapay zekâ çıkarımı cihaz üzerinde çalışır; hesap, telemetri veya bulut bağımlılığı yoktur.

> **Kapsam notu:** Bu depo şu anda `v0.1.0-ios-prototype` teslim adayını (iOS 17+, iPhone 13 referans cihazı) içerir. Bağımsız ARK-01 donanım istasyonu prototip sonrası fazdır.

---

## Öne çıkan özellikler

- **Tamamen çevrim dışı bilgi kütüphanesi:** SQLite FTS5 tabanlı hızlı Türkçe arama, Türkçe kök indirgeme (`turkishStem`), "nasıl yapılır?" sorularında pratik rehber önceliği, çok seviyeli kategori filtreleme ve Wikimedia Commons atıflı görseller.
- **Hikâyeler ve Okuma rafı:** 11 özgün Türkçe tam metin (kısa hikâyeler, denemeler, gezi yazıları, anlatılar) ayrı okuyucu ekranında (`StoryReaderView`) çevrim dışı açılır ve arama/RAG indeksinden tamamen ayrı tutulur.
- **Cihaz içi yerel asistan (`Qwen3 1.7B Q4_K_M` + `llama.cpp b9180`):**
  - **Sohbet odaklı yardımcı mod (varsayılan):** Düşük riskli sorularda ilgili yerel kaynak pasajlarını ve son sohbet bağlamını (çok turlu takip) modele vererek canlı token akışıyla adım adım Türkçe yanıt üretir.
  - **Katı kaynak modu (`Ayarlar → Yerel AI → Katı kaynak modu`):** Yalnızca kaynak kimliği, SHA-256 pasaj özeti, sayı/birim eşleşmesi ve ikinci model doğrulama geçişinden geçen kısa özetleri gösterir; doğrulama başarısızsa ham kütüphane pasajına döner.
- **Güvenlik öncelikli yönlendirme (`SafetyRouter`):** Aktif afet, tıbbi acil durum ve belirsiz yüksek riskli sorgular (eğitsel ifadeyle karışık yazılmış olsalar bile) model çağrılmadan önce durdurulur. Bölgeye uygun uzman onaylı acil kart varsa gösterilir; yoksa güvenli acil yardım yönlendirmesi ve çevrimiçi resmî kurum bağlantıları sunulur.
- **Gizlilik ve şeffaflık:** Hesap yok, veri toplama yok, reklam/analitik yok (`PrivacyInfo.xcprivacy`). Uygulama içinde **Üçüncü taraf lisansları** ekranı ve **Doğrula** (GGUF SHA-256 yeniden kontrol) düğmesi bulunur.
- **Çapraz platform C++20 CLI (`bi-tech`):** `--help`, `--version` ve gerçek SQLite/GGUF başlık kontrolü yapan `doctor` komutu.

---

## Güncel bilgi paketi özeti

| Metrik | Değer |
| --- | --- |
| Toplam kayıt (`articles`) | **603** (`595` makale + `8` resmî kurum bağlantısı) |
| Toplam pasaj (`chunks`) | **719** |
| Arama indeksli pasaj (`chunks_fts`) | **682** (`stories` FTS satırı: **0**) |
| Kaynak kaydı (`sources`) | **574** |
| Ana / toplam kategori | **9** kök / **22** toplam |
| Görsel manifesti (`LibraryImages`) | **349** eşleşmiş başlık, **311** tekil dosya (**349/349** Commons atıflı) |
| Onaylı acil durum kartı (`emergency_cards`) | **0** *(gerçek uzman onayı bekleniyor)* |
| Etiketli arama testi (`evaluate_retrieval.py`) | **54 / 54** geçti |
| Veritabanı şeması | `user_version = 2` (deterministik üretim + `db_metadata`) |

---

## Hızlı başlangıç

### Gereksinimler

- macOS + Xcode (iOS 17.0+ hedefi, paylaşılan **BiTech** şeması)
- Python 3.11+ (FTS5 destekli SQLite ile)
- CMake 3.23+ ve C++20 derleyici (yalnızca CLI için)

### 1. iOS projesini hazırlama

```sh
python3 tools/install_llama.py
python3 tools/build_db.py
python3 tools/evaluate_retrieval.py
python3 -m unittest tools/test_build_db.py
open BiTech.xcodeproj
```

- `install_llama.py` sabitlenmiş `llama.cpp b9180` iOS XCFramework paketini indirir, SHA-256 özetini doğrular ve `Vendor/` içine kurar.
- `build_db.py` deterministik `BiTech/knowledge.db` paketini üretir.
- Apple Team kimliği Git dışı `BiTech/Signing.local.xcconfig` dosyasında tutulur; farklı bir Mac'te kendi `DEVELOPMENT_TEAM` değerinizi ekleyin veya Xcode **Signing & Capabilities** bölümünden seçin.

### 2. Yerel model kurulumu (opsiyonel)

Uygulama **model olmadan da** kütüphane arama, okuma ve acil bilgi yönlendirme özellikleriyle tam çalışır. Yerel AI için önerilen model:

- **Model:** [`Qwen3-1.7B-Q4_K_M.gguf`](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/blob/main/Qwen3-1.7B-Q4_K_M.gguf) (`1.107.409.472` bayt, Apache-2.0)
- **SHA-256:** `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897`

Model uygulama paketine gömülmez. Dosyayı iPhone'a aktarıp **Ayarlar → Yerel model → GGUF model dosyası seç** adımından yükleyin; uygulama 2× boş alan ve SHA-256 doğrulaması yaptıktan sonra etkinleştirir. Ayrıntılar için [iPhone 13 kurulum rehberine](docs/iphone-13-setup.md) bakın.

### 3. C++20 CLI

```sh
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
./build/debug/bi-tech doctor
```

---

## Dokümantasyon

Tüm teknik ve süreç belgeleri [`docs/`](docs/README.md) altındadır:

| Belge | İçerik |
| --- | --- |
| [docs/README.md](docs/README.md) | Dokümantasyon dizini |
| [docs/architecture.md](docs/architecture.md) | Uygulama mimarisi, veri akışı, modüller ve SQLite şema v2 |
| [docs/safety-and-rag.md](docs/safety-and-rag.md) | `SafetyRouter`, karışık niyet koruması ve iki çalışma modu |
| [docs/knowledge-pipeline.md](docs/knowledge-pipeline.md) | Bilgi paketi, okuma rafı, görsel atıf ve deterministik üretim hattı |
| [docs/model-management.md](docs/model-management.md) | `llama.cpp`, `Qwen3 1.7B`, doğrulama, iptal ve bellek yönetimi |
| [docs/testing-and-ci.md](docs/testing-and-ci.md) | Birim/entegrasyon testleri, retrieval değerlendirmesi ve CI |
| [docs/iphone-13-setup.md](docs/iphone-13-setup.md) | Fiziksel cihaz imzalama ve GGUF aktarım adımları |
| [docs/ios-release.md](docs/ios-release.md) | `v0.1.0-ios-prototype` sürüm kaydı ve doğrulanmış kanıtlar |
| [docs/mobile-prototype-delivery-plan.md](docs/mobile-prototype-delivery-plan.md) | Teslim planı ve kabul kontrol listesi |
| [ROADMAP.md](ROADMAP.md) | Aşama takibi ve ilerleme günlüğü |
| [tools/KNOWLEDGE-SOURCES.md](tools/KNOWLEDGE-SOURCES.md) | Kaynak envanteri, lisans ve editoryal inceleme kuralları |
| [docs/adr/001-cli-first.md](docs/adr/001-cli-first.md) | Mimari karar kaydı: CLI öncelikli çekirdek |

---

## Depo yapısı

```text
Bi-Tech/
├── BiTech/                  # SwiftUI iOS uygulaması, varlıklar ve gizlilik manifesti
│   ├── BiTechApp.swift      # Sekmeler, Ana Sayfa, Kütüphane, Asistan, Acil Bilgi, Ayarlar, Lisanslar
│   ├── StoryReaderView.swift# Hikâyeler ve Okuma rafı çevrim dışı okuyucu
│   ├── KnowledgeStore.swift # Salt okunur SQLite FTS5 arama, bağlantı havuzu, hash doğrulama
│   ├── SafetyRouter.swift   # Kritik/belirsiz yüksek risk yönlendirme ve kart eşleştirme
│   ├── RAGEngine.swift      # Sohbet odaklı ve katı kaynak modlu yanıt orkestrasyonu
│   ├── InferenceEngine.swift# llama.cpp çıkarım, abort callback, 2 geçişli doğrulayıcı
│   ├── ModelStorage.swift   # GGUF içe aktarma, SHA-256 doğrulama, silme ve meşguliyet bildirimi
│   ├── LibraryImages/       # 311 yerel görsel + Wikimedia Commons atıflı manifest.json
│   └── PrivacyInfo.xcprivacy# Gizlilik manifesti
├── BiTechTests/             # SafetyRouter, RAGEngine, KnowledgeStore, ModelAndEngine XCTest
├── apps/cli/                # C++20 çevrim dışı CLI (--help, --version, doctor)
├── tools/                   # build_db.py, enrich_image_manifest.py, evaluate_retrieval.py, veri dosyaları
├── docs/                    # Mimari, güvenlik, model, test, kurulum ve teslim belgeleri
└── .github/workflows/ci.yml # SHA sabitli Ubuntu (DB/CLI) ve macOS (iOS) CI hattı
```

`models/`, `Vendor/`, `build/` ve üretilen `BiTech/knowledge.db` Git dışında tutulur; ilgili komutlarla yerel olarak yeniden üretilir.

---

## Gizlilik ve lisanslar

- **Uygulama kodu:** [GNU GPL v3.0](LICENSE)
- **Çıkarım motoru:** `llama.cpp` b9180 — MIT License
- **Önerilen model:** `Qwen3 1.7B Q4_K_M` — Apache License 2.0
- **Kütüphane kaynakları:** OpenStax (`CC BY-NC-SA 4.0`, model bağlamına alınmaz), Türkçe Vikipedi (`CC BY-SA 4.0`), Bi-Tech Pratik Rehberler ve Okuma Rafı (`Bi-Tech Özgün Rehber (uzman onaylı değildir)`).
- **Görseller:** Wikimedia Commons / Vikipedi kaynaklı; her görselin lisans, yazar ve dosya sayfası bağlantısı `BiTech/LibraryImages/manifest.json` ve makale ayrıntı ekranında yer alır.
- **Gizlilik:** Hesap, telemetri ve dış sunucuya sorgu gönderimi yoktur. Dış web bağlantıları yalnızca kullanıcı dokunduğunda açılır.
