# Yerel Model Yönetimi (`llama.cpp` + Qwen3)

Bi-Tech, dil modelini uygulama paketine **gömmez**; kullanıcı doğrulanmış GGUF dosyasını cihazda aktarır. Model olmadan da kütüphane arama, okuma rafı ve acil bilgi ekranı tam olarak çalışır.

## Sabitlenen çalışma zamanı ve modeller

| Bileşen | Sürüm / Boyut | SHA-256 | Lisans |
| --- | --- | --- | --- |
| `llama.cpp` iOS XCFramework | `b9180` | `179b2368059205c4a8451bdd05ed68a3752260450aeb377537a222afa98ee138` | MIT |
| `Qwen3-1.7B-Q4_K_M.gguf` *(önerilen)* | `1.107.409.472` bayt (~1,03 GiB) | `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897` | Apache-2.0 |
| `Qwen_Qwen3-0.6B-Q4_K_M.gguf` *(eski, uyumlu)* | `484.220.320` bayt (~462 MiB) | `9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14` | Apache-2.0 |

`Vendor/llama.xcframework` kurulumu:

```sh
python3 tools/install_llama.py
```

## Dosya konumu ve kurulum güvenliği (`ModelStorage`)

- Etkin model yolu: `Library/Application Support/BiTech/Models/active.gguf` (`isExcludedFromBackup = true`).
- **2× boş alan kontrolü:** İçe aktarma sırasında geçici kopya + mevcut model için `fileSize * 2` boş alan kontrol edilir.
- **GGUF magic + SHA-256:** İlk 4 baytın `"GGUF"` olduğu ve tüm dosya akışının beklenen 64 karakterli SHA-256 özetiyle eşleştiği doğrulanır.
- **Atomik değiştirme:** Doğrulama başarısız olursa veya kullanıcı iptal ederse önceki `active.gguf` korunur.
- **Elle yeniden doğrulama:** **Ayarlar → Yerel model → Doğrula** düğmesi kurulu dosyanın GGUF başlığını ve SHA-256 özetini yeniden hesaplar.
- **Arayüz kilidi:** İçe aktarma, doğrulama veya kaldırma sırasında `ModelStorage.stateChangedNotification` yayınlanır; `AssistantView` aktif çıkarımı iptal eder ve işlem bitene kadar gönderimi kilitler.

## Çıkarım parametreleri (`InferenceEngine`)

- Bağlam penceresi: `n_ctx = 2048`, `n_batch = 128`, `n_ubatch = 128`, `n_threads = 2`
- Donanım katmanları: Fiziksel cihazda önce Metal (`n_gpu_layers = 16`), hata durumunda CPU (`n_gpu_layers = 0`, flash attention kapalı) geri dönüşü. Simülatörde doğrudan CPU (`0`).
- **Sohbet odaklı mod (`generateOpenAnswer`):** Tekrar cezalı örnekleme (`penalties(64, 1.18)`, `top_k(40)`, `top_p(0.9)`, `temp(0.45)`, `dist(42)`), `outputLimit = 360`, her 2 tokenda canlı `onPartial` akışı.
- **Katı kaynak modu (`generateAnswer`):** Greedy örnekleme, üretim `outputLimit = 180`, bağımsız ikinci doğrulama geçişi `outputLimit = 8`.
- **İptal ve yaşam döngüsü:** `llama_set_abort_callback` ile aktif `llama_decode` iptal edilebilir. Uygulama arka plana geçince veya bellek uyarısı gelince (`didReceiveMemoryWarningNotification`) çıkarım iptal edilir.
- Model her sorgu sonunda serbest bırakılır (`defer { llama_model_free(model) }`).
