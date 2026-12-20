# Test ve CI Rehberi

Bi-Tech üç katmanda otomatik doğrulama kullanır: Python (veri/arama), CMake/CTest (C++20 CLI) ve XCTest (iOS çekirdek ve regresyon).

## 1. Yerel Python testleri

```sh
python3 tools/build_db.py
python3 -m unittest tools/test_build_db.py
python3 tools/evaluate_retrieval.py
```

- `test_build_db.py` (**5 test**): Türkçe küçük harf dönüşümü, pasaj bölme, `PRAGMA integrity_check`, `user_version = 2`, `content_version` biçimi, `stories` FTS dışlaması, pasaj SHA-256 doğrulaması ve `SOURCE_DATE_EPOCH` ile byte düzeyinde deterministik üretim.
- `evaluate_retrieval.py` (**54 senaryo**): OpenStax, Vikipedi, pratik rehberler, afet öncesi/sırası/sonrası, ormanda mahsur kalma, `"nasıl ateş yakcam?"`, eşleşmesiz gürültü sorgusu (`xyzqwe12345`).

## 2. C++20 CLI testleri

```sh
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
./build/debug/bi-tech doctor
```

`ctest` üç kontrolü doğrular: `cli_help`, `cli_version`, `cli_doctor`. `doctor` komutu `BiTech/knowledge.db` SQLite başlığını/boyutunu ve `models/*.gguf` GGUF başlıklarını/boyutlarını raporlar.

## 3. iOS XCTest paketi (`BiTechTests/`)

| Dosya | Kapsam |
| --- | --- |
| `SafetyRouterTests.swift` | 12 kritik konu, karbonmonoksit/gaz kaçağı ayrımı, önek yanlış pozitif negatif testleri (`Donma noktası`, `Komando`, `İnmek`, `Alev`, `Duman`), afet hazırlığı istisnaları (`Deprem çantasında neler olmalı?`), karışık niyet testleri ve kart eşleştirme |
| `RAGEngineTests.swift` | Kritik sorgularda `0` model çağrısı, eksik/yanlış kategori mesajları, katı modda doğrulama reddi (`generateOpen` `0` çağrı), onaylı kart akışı ve eksik DB geri dönüşü |
| `KnowledgeStoreTests.swift` | Şema ve sayımlar (`578` kayıt, `1.637` pasaj, `844` `chunks_fts`, `0` `stories` FTS satırı), kategori filtreleme ve hash doğrulama |
| `ModelAndEngineTests.swift` | Geçersiz hash, bozuk GGUF magic header, hash uyuşmazlığı, ondalık virgül/nokta normalizasyonu ve Türkçe sayı sözcüğü reddi |

Simülatör derleme ve test komutu:

```sh
xcodebuild -project BiTech.xcodeproj -scheme BiTech -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build-for-testing
```

*(Yerel makinede iOS Simulator runtime yoksa `BiTechTests` yürütmesi GitHub Actions `macos-latest` CI koşusunda doğrulanır.)*

## 4. GitHub Actions CI (`.github/workflows/ci.yml`)

Tüm dış aksiyonlar (`actions/checkout`, `actions/setup-python`, `actions/cache`) **commit SHA'larına sabitlenmiştir**.

- **`cli-and-db` (`ubuntu-latest`):** İki kez `build_db.py` çalıştırıp SHA-256 determinizmini doğrular; şema/sayım/`stories` FTS/pasaj hash/`LibraryImages` manifest↔disk senkronunu denetler; `evaluate_retrieval.py`, `test_build_db.py` ve CMake/CTest adımlarını koşar.
- **`ios-simulator` (`macos-latest`):** Önbellekli `llama.cpp b9180` XCFramework kurar, `knowledge.db` üretir, uygulamayı derler ve mevcut en güncel iPhone Simulator'da `BiTechTests` paketini çalıştırır.
