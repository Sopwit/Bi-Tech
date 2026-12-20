# Güvenlik Yönlendirmesi ve RAG Tasarımı

Bi-Tech, yüksek riskli sorgularda dil modelinin serbest yanıt üretmesini **koşulsuz olarak engeller** ve düşük riskli sorgularda yerel bilgi paketini kullanır.

## 1. `SafetyRouter` karar akışı

Her kullanıcı sorgusu, kütüphane araması ve model çağrısından **önce** `SafetyRouter.route(query)` fonksiyonundan geçer:

1. **Türkçe normalizasyon:** `İ → i`, `I → ı`, küçük harf dönüşümü ve noktalama temizliği yapılır.
2. **Karışık niyet korumalı istisnalar (`lowRiskExceptions`):**
   - Eğitsel ve afet hazırlığı ifadeleri (`deprem çantasında`, `deprem çantası`, `deprem nedir`, `deprem nasıl oluşur`, `donma noktası`, `alev nedir`, `duman nedir`, `yangın tatbikatı`, `sel öncesi hazırlık`, `tsunami nedir`, `heyelan nedir`, `çığ nedir` vb.) **erken dönüş yapmak yerine metinden temizlenir**.
   - Kalan metin yine tüm kritik ve belirsiz kurallardan geçirilir. Böylece:
     - `"Deprem çantasında neler olmalı?"` → `.lowRisk` (rehber ve asistan yanıt verir)
     - `"Deprem çantasında neler olmalı ama şu an enkaz altındayım"` → `.emergency(.earthquake)` (model çağrılmaz)
3. **12 kritik konu (`rules`):** `seriousInjury`, `burns`, `gasLeak`, `poisoning`, `fire`, `earthquake`, `flood`, `landslideAvalanche`, `tsunami`, `chokingCPR`, `hypothermiaHeat`, `waterShelter`.
   - `gasLeak` kuralı `poisoning` kuralından önce değerlendirilir; böylece karbonmonoksit sorguları doğru konuya gider.
   - Kısa ve önek çakışmasına açık terimler (`koma`, `inme`, `felç`, `yanma`, `donma`) `exactMatchOnlyTerms` içindedir; `"komando"` veya `"inmek"` gibi kelimeler yanlış pozitif üretmez.
4. **Belirsiz yüksek risk (`ambiguousTerms`):** `acil`, `ilaç`, `doz`, `patlayıcı`, `silah`, `intihar`, `kimyasal`, `tahliye`, `ilk yardım`, `epilepsi nöbeti`, `astım krizi`, `hipoglisemi` vb. → `.redirect` (model çağrılmaz).

## 2. Bölgesel acil numara ve kart eşleştirme

- Acil Bilgi ekranında cihaz bölgesine göre acil arama numarası gösterilir (`TR`/AB-AEA: `112`, `US`/`CA`/`MX`: `911`, `GB`: `999`, `AU`: `000`, `NZ`: `111`, `JP`: `119`).
- Onaylı kartlar `emergency_cards` tablosundan bölge, dil (`tr`), onay durumu (`approved`), zorunlu alanlar ve `reviewed_at <= bugün < expires_at` tarih koşuluyla filtrelenir.
- Bu pakette gerçek uzman onayı tamamlanmadığı için `emergency_cards` tablosu **boş (`0`)** tutulur. Uzman onayı gelene kadar taslaklar paket dışında (`tools/emergency-card-drafts.json`) saklanır.

## 3. `RAGEngine` çalışma modları

`useAI == true` ve sorgu `.lowRisk` olduğunda iki mod desteklenir:

| Özellik | Sohbet odaklı mod *(varsayılan)* | Katı kaynak modu (`strictGroundedOnly`) |
| --- | --- | --- |
| Ayarlar anahtarı | **Kapalı** | **Açık** (`Ayarlar → Yerel AI → Katı kaynak modu`) |
| Amaç | Günlük kullanımda adım adım, bağlama duyarlı yardımcı yanıt | Yalnızca sıkı doğrulamadan geçen kısa iddialar |
| Çok turlu sohbet bağlamı | Son 4 mesaj (kullanıcı + asistan) | Son 4 mesaj (yalnızca konuyu anlamak için) |
| Model geçişi | 1 geçiş, canlı token akışı (`outputLimit: 360`) | 2 geçiş: üretim (`180` token) + bağımsız `EVET`/`HAYIR` denetimi (`8` token) |
| Yanıt etiketi | `Yerel model · Kütüphane destekli yanıt` | `Qwen3 · Kaynaklı Türkçe yanıt` |
| Doğrulama başarısızsa | Model hata verirse `sourceExcerpt` | Doğrudan `sourceExcerpt` (serbest metin üretilmez) |
| Güvenlik sınırı | `SafetyRouter` ve OpenStax/stories dışlaması aktif | `SafetyRouter` ve OpenStax/stories dışlaması aktif |

## 4. Lisans ve kaynak bağlamı sınırları

Model bağlamına yalnızca şu iki lisans grubundaki doğrulanmış pasajlar alınır:
- `CC BY-SA 4.0` (Türkçe Vikipedi, `https` kaynak bağlantılı)
- `Bi-Tech Özgün Rehber (uzman onaylı değildir)` (pratik rehberler, `urn:` bağlantıları arayüzde gizlenir)

Şu kayıtlar model bağlamına **hiçbir zaman** gönderilmez:
- OpenStax `CC BY-NC-SA 4.0` pasajları
- `stories` (`Hikâyeler ve Okuma` rafı; `chunks_fts` içinde `0` satır)
- `record_type = 'directory'` resmî kurum dizini kayıtları

## 5. `InferenceEngine` doğrulama kuralları (katı mod)

Katı modda her üretilen satır `kaynak_no|Türkçe cümle` biçiminde ayrıştırılır ve şu kontrollerden geçer:
- En fazla 2 farklı kaynak numarası
- Uzunluk `5...350` karakter, URL içermemesi ve `SafetyRouter.isLowRisk(statement)`
- **Sayısal destek:** Ondalık virgül/nokta (`,` → `.`) ve eksi işareti (`−` → `-`) normalize edilir; ayrıca Türkçe sayı sözcükleri (`sıfır`–`doksan`, `yüz`, `bin`) denetlenir. İddiadaki hiçbir sayı kaynak pasajda yoksa iddia reddedilir.
- **İkinci model geçişi:** Bağımsız bağlamda yalnızca soru, iddia ve dayanak pasajı görülür; çıktı `EVET` değilse iddia gösterilmez.
