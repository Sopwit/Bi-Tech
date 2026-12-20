# iOS Prototip Teslim Kaydı

Sürüm adayı: **`v0.1.0-ios-prototype`**
Durum: Fiziksel cihaz kabul akışları, CI/Simulator XCTest yürütmesi ve 20 sorguluk Instruments ölçüm raporu bekliyor. Sürüm etiketi henüz oluşturulmadı.

## Güncel derleme ve paket kanıtı

- **Cihaz derlemesi:** `0.0.1` · build `11`. Yenilenen mobil arayüz ve bölümlü çevrimdışı kütüphane iPhone 13’e imzalı olarak yüklendi.
- **Bilgi paketi (`BiTech/knowledge.db`, şema v2):**
  - İçerik sürümü `2026-12-20-c8ef9c4e`. İmzalı uygulama paketine gömülen dosya yerel bilgi paketiyle birebir eşleşti.
  - Sayımlar: `578` toplam (`570` makale + `8` resmî kurum bağlantısı), `1.637` pasaj (`844` `chunks_fts`, `0` `stories` FTS satırı), `549` kaynak, `0` onaylı acil kart, `9` kök / `22` toplam kategori.
  - Okuma rafı: `11` özgün Türkçe tam metin (`StoryReaderView`, RAG indeksinden ayrı).
  - Görsel manifesti (`BiTech/LibraryImages/`): `330` başlık eşlemesi, `292` tekil dosya, `330/330` Wikimedia Commons `file_page_url` + lisans/yazar bilgisi, `0` ölü/sahipsiz kayıt.
  - Deterministik üretim: `SOURCE_DATE_EPOCH` ile byte düzeyinde aynı SHA-256 (`tools/test_build_db.py`).
- **Otomatik doğrulama sonuçları:**
  - `python3 -m unittest tools/test_build_db.py`: `5/5` geçti
  - `python3 tools/evaluate_retrieval.py`: `75/75` geçti
  - `ctest --preset debug`: `3/3` geçti (`bi-tech doctor` SQLite + GGUF başlıklarını doğruladı)
  - iOS `build-for-testing`: `** TEST BUILD SUCCEEDED **`
  - Yerel Swift çekirdeğinde 75/75 sorgu ile rehber alıntısı, tam metin erişimi ve kritik yönlendirme doğrulandı. Fiziksel cihaz kabul akışları açık.

## Sabitlenen bağımlılıklar

| Bileşen | Sürüm / Boyut | SHA-256 | Lisans |
| --- | --- | --- | --- |
| `llama.cpp` | [b9180 iOS XCFramework](https://github.com/ggml-org/llama.cpp/releases/tag/b9180) | `179b2368059205c4a8451bdd05ed68a3752260450aeb377537a222afa98ee138` | MIT |
| `Qwen3 1.7B` *(önerilen)* | [Q4_K_M GGUF, `1.107.409.472` bayt](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/blob/main/Qwen3-1.7B-Q4_K_M.gguf) | `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897` | Apache-2.0 |
| `Qwen3 0.6B` *(eski, uyumlu)* | [Q4_K_M GGUF, `484.220.320` bayt](https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/blob/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf) | `9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14` | Apache-2.0 |

## Asistan yanıtı

Pratik rehberler yerel metinden gösterilir. Genel bilgi sorularında model yalnızca doğrulanabilir Vikipedi pasajlarıyla özet üretir. Kullanıcıya ulaşan modellerden üretilmiş iddialar kaynak, sayı ve ikinci geçiş denetiminden geçer. Sorgu bütün temel kavramlarıyla eşleşmiyorsa ilgili kaynak bulunmadığı belirtilir.

## Kabul ölçütleri durumu

| Teslim maddesi | Durum | Kaydedilecek kanıt |
| --- | --- | --- |
| Cihaz kurulumu | Build `11` doğrulandı | iPhone 13 üzerinde `com.sopwit.BiTech`, sürüm `0.0.1` |
| Yerel çıkarım | Kod hazır, ölçüm bekliyor | `llama.cpp b9180`, `Qwen3-1.7B-Q4_K_M`, `abort_callback`, Metal→CPU geri dönüş |
| Uçak modu | Bekliyor | Mac bağlantısı olmadan yeniden açılış, arama ve düşük riskli yanıt |
| Geri dönüşler | Birim testi hazır, cihaz testi bekliyor | Model eksik/bozuk, 2× disk kontrolü, bellek baskısı, arka plan, kritik sorgu |
| Kaynak ve güvenlik | Paket doğrulandı | `578` kayıt, `330/330` görsel atıfı, `LicensesView`, `PrivacyInfo.xcprivacy`, `0` onaylı acil kart |
| Erişilebilirlik | Bekliyor | Dynamic Type, VoiceOver, klavye odağı ve farklı ekran boyutları |
| Ölçümler | Bekliyor | En az 20 sorgu: soğuk/sıcak açılış, p95 arama (`< 300 ms`), ilk token, token/sn, tepe RAM (`≤ 2,0 GB`), kurulu boyut (`~1,2 GB`) |
