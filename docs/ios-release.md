# iOS prototip teslim kaydı

Sürüm adayı `v0.1.0-ios-prototype`. Fiziksel cihaz kabul akışları, XCTest çalışma zamanı koşusu (Simulator/CI) ve 20 sorguluk cihaz ölçüm raporu bekliyor. Sürüm etiketi henüz oluşturulmadı.

## Güncel derleme ve paket kanıtı

- **Referans commit:** `main` (okuma kitaplığı derlemesi)
- **Bilgi paketi (`BiTech/knowledge.db`, şema v2):**
  - `content_version`: `2026-12-20-e6d0b276`
  - `source_manifest_sha256`: `e6d0b276e84c70df1dddb30c5001e60e4b573acea04a8992028d1df0811f4be8`
  - Deterministik SHA-256 (`SOURCE_DATE_EPOCH=1797724800`): `dce2f00366b9927927efbc8fd68192a923e3bf5014dddd73be068457abe3eacd` (`2.330.624` bayt)
  - Sayımlar: `603` toplam (`595` makale + `8` resmî kurum bağlantısı), `718` pasaj (`681` `chunks_fts`, `0` `stories` FTS satırı), `574` kaynak, `0` onaylı acil kart, `9` ana / `22` toplam kategori.
- **Kütüphane görselleri (`BiTech/LibraryImages/`):** `349` kayıt, `311` tekil dosya, `0` ölü/sahipsiz kayıt; `349/349` kayıt Wikimedia Commons `file_page_url` ve lisans/yazar bilgisiyle zenginleştirildi (`tools/enrich_image_manifest.py`).
- **Otomatik doğrulama sonuçları (yerel geliştirme makinesi):**
  - `git diff --check`: temiz
  - `python3 -m unittest tools/test_build_db.py`: `5/5` geçti (determinizm, bütünlük, şema v2, `stories` FTS dışlaması, pasaj hash)
  - `python3 tools/evaluate_retrieval.py`: `53/53` geçti
  - `ctest --preset debug`: `3/3` geçti (`bi-tech doctor` gerçek SQLite ve GGUF başlıklarını doğruladı)
  - `xcodebuild ... build` (iPhone 13, `com.sopwit.BiTech`): `** BUILD SUCCEEDED **`, cihazda yüklü
  - `xcodebuild ... build-for-testing` (iOS Simulator): `** TEST BUILD SUCCEEDED **` (yerel iOS Simulator runtime kurulu olmadığı için XCTest yürütmesi CI `macos-latest` veya uyumlu cihazda doğrulanmalı)
- **Yanıt güvenliği ve kaynak doğrulaması düzeltmeleri (`6d1f9f4`):**
  - `RAGEngine.swift`: doğrulama reddedildiğinde veya yeterli doğrulanmış kanıt yoksa `openFallback` / `generalAI` üretimi tamamen engellendi; doğrudan `sourceExcerpt` (kütüphane pasajları) dönüyor.
  - `SafetyRouter.swift`: `lowRiskExceptions` erken dönüş yerine metinden temizleniyor; böylece eğitsel ifade ile acil belirtiyi birleştiren karışık niyetli sorgular (`"Deprem nasıl oluşur ama şu an enkaz altındayım"` vb.) kritik yönlendirmeye düşüyor.
  - `InferenceEngine.swift`: `llama_set_abort_callback` ve Türkçe sayı sözcüğü normalizasyonu (`bir`–`bin`) eklendi.
  - `KnowledgeStore.swift`: salt okunur SQLite bağlantı önbelleklemesi ve `WITH RECURSIVE` kategori sayımı eklendi.
  - `BiTechApp.swift`: asenkron görsel yükleme (`LibraryAsyncImage`), **Üçüncü taraf lisansları** ekranı, Ayarlar'da **Doğrula** (SHA-256 yeniden kontrol) düğmesi ve model işlemi sırasında Asistan kilidi eklendi.

| Teslim maddesi | Durum | Kaydedilecek kanıt |
| --- | --- | --- |
| Cihaz kurulumu | Kuruldu (`6d1f9f4`) | Apple Team, iPhone 13, iOS 27.3, `com.sopwit.BiTech` imzalı kurulum; kullanıcı tarafından uçak modu yeniden açılış kanıtı bekliyor |
| Yerel çıkarım | Kod hazır, ölçüm bekliyor | llama.cpp b9180, `Qwen3-1.7B-Q4_K_M.gguf` (`1.107.409.472` bayt), SHA-256 doğrulama, `llama_set_abort_callback` |
| Uçak modu | Bekliyor | Mac bağlantısı olmadan yeniden açılış, çevrim dışı arama ve düşük riskli kaynaklı yanıt |
| Geri dönüşler | Birim testi hazır, cihaz testi bekliyor | Model eksik, DB/model bozuk, disk dolu (2× kontrol), bellek baskısı, arka plan, kritik ve kaynak dışı sorgu |
| Kaynak ve güvenlik | Paket doğrulandı | `603` kayıt, `349/349` görsel atıfı, `LicensesView`, `PrivacyInfo.xcprivacy`; gerçek acil kartlar uzman onayı bekliyor (`0` onaylı kart) |
| Erişilebilirlik | Bekliyor | Dynamic Type, VoiceOver, klavye odağı ve farklı ekran boyutları |
| Ölçümler | Bekliyor | En az 20 sorgu, soğuk/sıcak açılışlar, p95 arama, ilk token, token/sn, tepe RAM ve kurulu/geçici boyut |

Planlama eşikleri iPhone 13'te arama p95 < 300 ms, AI tepe RAM ≤ 2,0 GB ve `Qwen3 1.7B Q4_K_M` ile yaklaşık 1,2 GB kurulu boyuttur (eski `0.6B` seçeneğiyle ~600 MB). Kapsam, ölçüm yöntemi ve sonuçlar sürüm notuna işlenir. Kabul ölçütleri sağlandığında aday etiketlenir.

## Sabitlenen bağımlılıklar

| Bileşen | Sürüm ve kaynak | SHA-256 |
| --- | --- | --- |
| llama.cpp (MIT) | [b9180 iOS XCFramework](https://github.com/ggml-org/llama.cpp/releases/tag/b9180) | `179b2368059205c4a8451bdd05ed68a3752260450aeb377537a222afa98ee138` |
| Qwen3 1.7B (Apache-2.0) | [Q4_K_M GGUF, 1.107.409.472 bayt](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/blob/main/Qwen3-1.7B-Q4_K_M.gguf) | `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897` |
| Qwen3 0.6B (Apache-2.0, eski) | [Q4_K_M GGUF, 484.220.320 bayt](https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/blob/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf) | `9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14` |

Türkçe yanıt için 2048 token bağlam ve greedy örnekleme kullanılır. Üretim en fazla 140, ayrı kanıt değerlendirmesi en fazla 8 çıktı tokenı kullanır. Her iddianın kaynak kimliği ve sayıları (virgül/nokta ve Türkçe sayı sözcükleri dahil) uygulama düzeyinde kontrol edilir. Dayanak metni SQLite’dan alınır ve hash ile yeniden doğrulanır. Doğrulama reddedilirse veya kanıt yetersizse serbest model metni üretilmez; kütüphane pasajları gösterilir. İkinci model geçişinin başarısı fiziksel cihazda henüz ölçülmedi. Kritik ve belirsiz yüksek riskli sorgular (birleşik niyetli sorgular dahil) `SafetyRouter` ile modelden önce yönlendirilir; onaylı kart yoksa güvenli acil yardım mesajı gösterilir.
