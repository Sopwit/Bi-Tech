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

## 3. Asistanın kaynak seçimi ve yanıtı

FTS5, asistan aramasında sorunun anlamlı sözcüklerinin aynı aday pasajın başlığı, bölümü veya içeriğinde birlikte bulunmasını ister. Türkçe çekim çeşitleri her sözcük için ayrı değerlendirilir. Kütüphane aramasında keşif amacıyla kısmi eşleşme kullanılabilir.

İlk sonuç bir pratik rehberse, soruda belirtilen amaç, kullanım, uygulama, süre veya sınırlar bölümü doğrudan gösterilir. Birden fazla bölüm istenirse ilgili bölümler rehber sırasıyla gösterilir. Bölüm niyeti olmayan sorularda ilk yerel pasaj görünür. Kullanıcı kaynak ayrıntısından metnin tamamını yerelde açabilir. Model açıkken genel bilgi için yalnızca `CC BY-SA 4.0` Vikipedi pasajları doğrulanıp işlenir. Kaynak yoksa, üretim yapılamazsa veya model doğrulaması reddederse sonuç mevcut yerel alıntılarla ya da yetersiz kanıt durumuyla sınırlanır.

## 4. Model bağlamı sınırları

Aşağıdaki içerikler model bağlamının dışında tutulur.

- Bi-Tech pratik rehberleri
- OpenStax `CC BY-NC-SA 4.0` pasajları
- `stories` (`Hikâyeler ve Okuma` rafı; `chunks_fts` içinde `0` satır)
- `record_type = 'directory'` resmî kurum dizini kayıtları

## 5. `InferenceEngine` doğrulama kuralları

Katı kaynak modunda (`strictGroundedOnly = true`) üretilen her satır `kaynak_no|Türkçe cümle` biçiminde ayrıştırılır ve şu kontrollerden geçer:
- En fazla 2 farklı kaynak numarası
- Uzunluk `5...350` karakter, URL içermemesi ve `SafetyRouter.isLowRisk(statement)`
- **Sayısal destek:** Ondalık virgül/nokta (`,` → `.`) ve eksi işareti (`−` → `-`) normalize edilir; ayrıca Türkçe sayı sözcükleri (`sıfır`–`doksan`, `yüz`, `bin`) denetlenir. İddiadaki hiçbir sayı kaynak pasajda yoksa iddia reddedilir.
- **İkinci model geçişi:** Bağımsız bağlamda yalnızca soru, iddia ve dayanak pasajı görülür; çıktı `EVET` değilse iddia gösterilmez.

## 6. Sohbet odaklı yardımcı mod (`strictGroundedOnly = false`)

Varsayılan kullanıcı ayarında (`Ayarlar → Yerel AI → Katı kaynak modu` kapalıyken):
- `SafetyRouter` yine modelden **önce** çalışır; kritik, karışık niyetli acil ve belirsiz yüksek riskli sorgularda model çağrılmaz.
- Kütüphanede eşleşme varsa (`CC BY-SA 4.0` veya `Bi-Tech Özgün Rehber`) kaynak pasajlarıyla birlikte canlı akışta yanıt üretilir (`Yerel model · Kütüphane destekli yanıt`).
- Kütüphanede eşleşme yoksa model kendi genel bilgisinden yardımcı olur (`Yerel model · Kütüphane dışı yardımcı yanıt`).
- Yanıt bütçesi dinamik olarak `min(768, n_ctx - prompt.count)` ile belirlenir; önceki sohbet bağlamı yalnızca mevcut soru bağlantılıysa kullanılır (konu kayması ve alakasız kaynak karışmasını önlemek için).
- Kısa arka plan geçişlerinde üretim `UIBackgroundTask` ile devam eder.
