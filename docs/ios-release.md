# iOS prototip teslim kaydı

Sürüm adayı `v0.1.0-ios-prototype`. Cihaz doğrulaması ve kabul ölçümleri ertelendi. Sürüm etiketi henüz oluşturulmadı.

| Teslim maddesi | Kaydedilecek kanıt |
| --- | --- |
| Cihaz kurulumu | Apple Team, iPhone 13, iOS sürümü, uygulama açılışı ve build kimliği |
| Yerel çıkarım | llama.cpp sürümü, XCFramework hash'i, GGUF kimliği, lisans, dosya hash'i, context ve sampling |
| Uçak modu | Mac bağlantısı olmadan yeniden açılış, çevrim dışı arama ve düşük riskli kaynaklı yanıt |
| Geri dönüşler | Model eksik, DB/model bozuk, disk dolu, bellek baskısı, arka plan, kritik ve kaynak dışı sorgu |
| Kaynak ve güvenlik | Bilgi paketi lisans envanteri, bölge ve revizyon, kritik kartlar için uzman onayı |
| Erişilebilirlik | Dynamic Type, VoiceOver, klavye odağı ve farklı ekran boyutları |
| Ölçümler | En az 20 sorgu, soğuk/sıcak açılışlar, p95 arama, ilk token, token/sn, tepe RAM ve kurulu/geçici boyut |

Planlama eşikleri iPhone 13'te arama p95 < 300 ms, AI tepe RAM ≤ 2,0 GB ve `Qwen3 1.7B Q4_K_M` ile yaklaşık 1,2 GB kurulu boyuttur (eski `0.6B` seçeneğiyle ~600 MB). Kapsam, ölçüm yöntemi ve sonuçlar sürüm notuna işlenir. Kabul ölçütleri sağlandığında aday etiketlenir.

## Sabitlenen bağımlılıklar

| Bileşen | Sürüm ve kaynak | SHA-256 |
| --- | --- | --- |
| llama.cpp (MIT) | [b9180 iOS XCFramework](https://github.com/ggml-org/llama.cpp/releases/tag/b9180) | `179b2368059205c4a8451bdd05ed68a3752260450aeb377537a222afa98ee138` |
| Qwen3 1.7B (Apache-2.0) | [Q4_K_M GGUF, 1.107.409.472 bayt](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/blob/main/Qwen3-1.7B-Q4_K_M.gguf) | `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897` |
| Qwen3 0.6B (Apache-2.0, eski) | [Q4_K_M GGUF, 484.220.320 bayt](https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/blob/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf) | `9acfc1e001311f34b4252001b626f2e466d592a42065f66571bff3790d4e1b14` |

Türkçe yanıt için 2048 token bağlam ve greedy örnekleme kullanılır. Üretim en fazla 140, ayrı kanıt değerlendirmesi en fazla 8 çıktı tokenı kullanır. Her iddianın kaynak kimliği ve sayıları uygulama düzeyinde kontrol edilir. Dayanak metni SQLite’dan alınır ve hash ile yeniden doğrulanır. İkinci model geçişinin başarısı fiziksel cihazda henüz ölçülmedi. Kritik ve belirsiz yüksek riskli sorgular `SafetyRouter` ile modelden önce yönlendirilir; onaylı kart yoksa güvenli acil yardım mesajı gösterilir.
