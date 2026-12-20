# Bi-Tech iOS prototip takibi

Kaynak **Bi-Tech iOS Roadmap Rev. 0.3**, 20 Aralık 2026. Depo belgede `Sopwit/Bi-Tech` olarak belirtiliyor. Kod lisansı GPLv3.
Geliştirme **Aşama 1–5** kapsamında ilerliyor. Yerel Apple Team yapılandırıldı. iPhone 13 eşleştirildi ve Xcode hedefi olarak hazır. Bi-Tech 0.0.1 proje sürümü build 10; iPhone 13’e güncel Qwen3 1.7B modeli (`active.gguf`) ve `knowledge.db` (603 kayıt, 719 pasaj, 574 kaynak) kuruldu. Yerel çıkarım ve Aşama 6 kabul ölçümleri bekliyor. XCTest regresyon hedefi ve 54/54 geçen retrieval değerlendirmesi hazır; testlerin Simulator ve cihazda çalıştırılması bekliyor. İlk sprint tahmini **5–7 geliştirici günü**.

Prototip, iPhone 13'te uçak modunda Türkçe kütüphane araması ve düşük riskli sorulara kaynaklı yerel AI yanıtı sunar. Model ve veri cihazda çalışır. Model kaldırıldığında kütüphane ve acil bilgi ekranı kullanılabilir. Kritik sorular uygun uzman onaylı kart veya güvenli yönlendirme alır.

Görevleri kabul ölçütü doğrulanınca işaretle. İlerleme günlüğüne derleme, cihaz, test sonucu ve varsa commit kaydını ekle. Geçiş koşulu sağlandığında sonraki aşamaya başla.

| Aşama | Sürüm hedefi | Tahmin | Geçiş koşulu |
| --- | --- | --- | --- |
| 0 · Xcode | v0.0.1 | Yarım gün | Bi-Tech iPhone 13'te açılır |
| 1 · Model | v0.0.2 | 1 gün | Gerçek cihaz uçak modunda yerel token üretir |
| 2 · Knowledge | v0.0.3 | 1 gün | Yerel SQLite’da afet ve güvenlik odağına uygun kaynaklı Türkçe katalog |
| 3 · Retrieval | v0.0.3 | Yarım gün | Model kapalıyken Türkçe FTS5 araması ve kaynak görüntüleme |
| 4 · Hard RAG | v0.0.4 | 1 gün | Kaynakla desteklenen yanıt ve güvenli geri dönüşler |
| 5 · UI ve güvenlik | v0.1.0-ios-prototype | 1 gün | Temel ekranlar AI olmadan çalışır, kritik sorular model çağırmaz |
| 6 · Test ve teslim | v0.1.0-ios-prototype | 1–2 gün | Cihaz regresyonu, ölçüm ve sürüm etiketi |

## 0 — Xcode projesi

- [x] Mevcut depoya `BiTech.xcodeproj` ekle, Swift ve SwiftUI ile görünen uygulama adını Bi-Tech yap.
- [x] Ortamı kaydet. Xcode 27.3 (27C47), iPhoneOS SDK 27.3, uv 0.14.0 ve `origin` olarak `Sopwit/Bi-Tech` doğrulandı.
- [x] `com.sopwit.BiTech` bundle kimliğini, iOS 17.0 dağıtım hedefini, otomatik imzalamayı ve paylaşılan BiTech şemasını yapılandır.
- [x] Geçerli Apple Development kimliğinin takımını otomatik imzalama için yerel Xcode yapılandırmasına ekle.
- [x] iOS 27.3 yüklü iPhone 13'ü CoreDevice üzerinden bağla ve Mac ile eşleştir.
- [x] iPhone 13’te Geliştirici Modu’nun açık olduğunu, geliştirici hizmetlerinin erişilebilir olduğunu ve Xcode’un cihazı BiTech hedefi olarak listelediğini doğrula.
- [x] Otomatik provisioning ile imzalı Debug derlemesini oluştur ve `com.sopwit.BiTech` uygulamasını iPhone 13’e kur.
- [x] Build 2, iPhone 13 üzerinde kullanıcı tarafından açıldı. Kullanıcı kontrolünde sorun bildirilmedi.
- [x] GGUF model dizinini, üretilen DB’yi, DerivedData ve Xcode kullanıcı ayarlarını Git dışında tut. Proje ayarları, küçük fixture'lar ve lisans manifestleri depoda kalsın.

## 1 — Cihazda yerel model

- [x] llama.cpp b9180 iOS XCFramework paketini Xcode hedefinde bağlantı ve gömme aşamalarına ekle. Resmî paket indirildi, yayımlanan SHA-256 doğrulandı ve yerel `Vendor` dizinine kuruldu.
- [ ] iPhone 13 üzerinde imzalı uygulamada XCFramework yüklenmesini doğrula.
- [x] Qwen3 0.6B Q4_K_M dağıtımının kaynağını, Apache-2.0 lisansını, 484.220.320 bayt boyutunu ve SHA-256 değerini kaydet. Thinking kapalı Qwen3 istemi, 2048 token bağlam ve Türkçe üretim için 140, ayrı doğrulama için 8 çıktı tokenı kullan.
- [x] Önerilen GGUF dosyasını Mac'e indir, 484.220.320 bayt boyutunu ve yayımlanan SHA-256 değerini doğrula. Dosya `models/Qwen_Qwen3-0.6B-Q4_K_M.gguf` olarak aktarıma hazır.
- [x] SHA-256 değeri doğrulanmış GGUF dosyasını iPhone 13’te uygulamanın etkin model yolu `Library/Application Support/BiTech/Models/active.gguf` konumuna aktar.
- [ ] İlk yerel çıkarımı daha sonra doğrula.
- [x] Files üzerinden uygulama alanına aktarma ve kaldırmayı ekle. Disk alanını, dosya boyutunu ve hash'i doğrula. Başarılı aktarımı geçici dosyadan etkinleştir, yeniden edinilebilir dosyaları yedekten hariç tut.
- [x] Modeli gerektiğinde aç. Çıkarımı depolama aktöründe seri çalıştır, iptali token adımlarında işle ve her sorgu sonunda modeli ve bağlamı boşalt. Bellek uyarısı ve arka plana geçişte iptal iste.
- [ ] Cihazda iptal gecikmesini, Metal ve CPU geri dönüşünü ölç.
- [ ] Uçak modunda düşük riskli deneme sorgusunda token üretimini, iptali ve model boşaltmayı doğrula. İlk süre, RAM ve ısı gözlemlerini kaydet. Bu aşamada serbest üretim yalnızca entegrasyon denemesinde kullanılır.

## 2 — Yerel bilgi motoru

- [x] `build_db.py` ile 10 Türkçe geliştirme örneğinden pilot DB oluştur.
- [x] *(Tarihsel kayıt)* 55 OpenStax temelli bilgi yazısına editoryal olarak seçilmiş 45 Türkçe Vikipedi girişi ekle. Önceki genişletmede 147 konu yazısı, 159 pasaj ve 126 kaynak kaydı vardı; güncel paket 603 kayıt / 719 pasaj / 574 kaynaktır.
- [x] İlk yardım, genel güvenlik ve afet hazırlığına AFAD, Türk Kızılay ve Sağlık Bakanlığı için sekiz resmî kaynak bağlantısı ekle. Kaynak adresi ve özgün dizin açıklaması çevrim dışı görünür.
- [x] *(Tarihsel kayıt)* Önceki genel koleksiyonu yayın kapsamıyla daralt (o anlık görüntü: 147 konu yazısı, 159 pasaj, 126 kaynak, 8 resmî bağlantı). Kaynak dizinini RAG adaylarından ayır.
- [ ] Vikikitap ve kurum içeriğinin yeniden dağıtım koşullarını tam metin eklenmeden önce içerik bazında tamamla.
- [x] Yerel pakette yazar, dil, kaynak, baskı ve lisansı sakla. Kısa yazıları bütün hâlinde kaynak pasajı olarak sakla ve pasaj hash’i üret.
- [x] Yayıncı bağlantılarını ilgili kitap bölümüne bağla. Uzun metinleri başlık, paragraf ve cümle sınırlarına göre ayır. Her pasaja sıra, bölüm ve hash ata.
- [x] MediaWiki aday anlık görüntüsüne edinim tarihi ve bekleyen inceleme durumu ekle. Üretim yalnız genel riskli, editoryal olarak seçilmiş yazıları alır.
- [x] `articles`, `chunks`, `chunks_fts` ve `emergency_cards` şemalarını uygulama bundle’ındaki SQLite paketine ekle. Swift `KnowledgeStore` salt okunur ve parametreli sorgular kullanır.
- [ ] Yeni şema ile cihazda arama ve kart akışını doğrula.
- [ ] Aynı girdiden DB'yi tekrar üret ve cihazda makale, pasaj ve kaynak ayrıntısının okunabildiğini doğrula.

## 3 — Çevrim dışı arama

- [ ] FTS5 sanal tablo desteğini iPhone 13'te dene. Gerekirse FTS5 etkin, sürümü sabit SQLite kullan.
- [x] Türkçe I/İ/ı/i normalizasyonu, parametreli FTS terimleri ve BM25 sıralaması uygula. Asistan en fazla beş aday kullanır.
- [x] *(Tarihsel kayıt)* 147 konu yazısını sekiz ana kategorili ve alt kategorilere genişletilebilen yapıda grupla (güncel paket: 9 ana / 22 toplam kategori, 603 kayıt). SQLite üzerinden içerik sayılarını göster ve ana/alt kategori seçimini Kütüphane ile Asistan sorgularına uygula.
- [x] 20 etiketli sorguyu [arama kabul dosyasında](tools/retrieval-cases.tsv) hazırla. Boş beklenen sütun eşleşme olmamasını belirtir.
- [x] *(Tarihsel kayıt)* Sorguları `tools/evaluate_retrieval.py` ve `KnowledgeStore` XCTest regresyonuyla otomatik değerlendir. İlk 20 senaryo 20/20 geçti; güncel değerlendirme 54/54 geçmektedir.
- [ ] AI kapalı ve uçak modu açıkken sonuçtan yerel kaynağa geçişi cihazda doğrula.

## 4 — Swift Hard RAG

- [x] `SafetyRouter` ile kritik ve belirsiz yüksek riskli sorguları üretimden önce yönlendir. Uygun onaylı kart veya güvenli yardım yönlendirmesi göster.
- [x] FTS5 ile tüm arşivde veya seçili kategoride en fazla beş aday seç. Üretim bağlamına kimliği ve hash’i doğrulanmış en fazla üç CC BY-SA 4.0 Vikipedi pasajı al. Bağlam bütçesini tokenizer ile sınırla.
- [x] Yerel modele en fazla iki kaynaklı Türkçe iddia ürettir. Çıktıyı kaynak numarası, sayı desteği ve bağımsız bağlamda ikinci model geçişiyle değerlendir.
- [ ] Türkçe üretimin ve ikinci model geçişinin doğruluğunu desteklenen ve yetersiz kanıt örnekleriyle ölç.
- [x] Swift cevap kontratında `groundedSummary`, `sourceExcerpt`, `insufficientEvidence`, `restricted` ve `unavailable` durumlarını kullan. Özet ve kaynak metadatasını yerel pasaj kimliklerine bağla.
- [x] Uzman onaylı kartlar sağlandığında asistan için `emergencyCard` cevap akışını bağla.
- [x] Dayanak pasajın kimliğini, makale bağını, bölümünü, sırasını ve SHA-256 değerini yeniden doğrula. Yanıtta yeni sayılara izin verme. İddialar ikinci geçişten onay almazsa üretilen metni gösterme.
- [x] Kaynak yok, yanlış ID, çelişki, model kapalı, kritik sorgu ve kaynak içinde talimat bulunan metinler için `BiTechTests` regresyonlarını ekle.
- [ ] Bu regresyonları Simulator ve cihazda çalıştırıp sonuçlarını kaydet.

## 5 — SwiftUI ekranları ve güvenlik

- [x] Ana sayfada yerel SQLite içeriğini ve FTS indeksini okuyarak çevrim dışı kütüphane durumunu göster. Kontrol, boş ve erişilemiyor durumlarını ayır.
- [x] Kütüphanede arama, kategori, makale ve kaynak/lisans ayrıntısı sun.
- [x] Assistant'ta kaynak pasajı, iptal, yetersiz kanıt ve hata durumlarını göster. Settings'te GGUF içe aktar/kaldır ve dosya boyutunu göster.
- [x] Asistanı aktarılan model üzerinden yerel aday seçimine bağla. Model yoksa, çıktı geçersizse veya çıkarım başarısızsa FTS5 sonuçlarını göster.
- [x] Yerel AI aç/kapat tercihini kalıcı kaydet. AI kapalıyken Asistan doğrudan SQLite kaynaklarını gösterir ve model çağırmaz.
- [ ] Dil tercihini ve yeni ekran davranışlarının cihaz doğrulamasını tamamla.
- [x] Emergency ekranını modelden bağımsız, seçili cihaz bölgesine uyan, kaynak ve inceleme alanları dolu, süresi geçmemiş onaylı kartları okuyacak şekilde bağla. Kart yoksa genel yardım yönlendirmesini göster.
- [x] Dört kritik kartın taslak kayıtlarını paket dışında tut.
- [ ] Uzman onaylı kart içeriğini temin et ve yayın onay sürecini tamamla. Bu pakette onaylı kart içeriği bulunmuyor.
- [ ] AI kapalı ve model yüklenirken temel gezinmeyi doğrula. Yüklenme, boş ve hata durumlarını, klavye odağını, farklı ekran boyutlarını, büyük dokunma alanlarını, Dynamic Type ve VoiceOver'ı test et.
- [ ] Gizlilik davranışını doğrula. Hesap ve telemetri yok. Hassas veri ve sorgu geçmişi varsayılan olarak toplanmaz.

## 6 — Fiziksel cihaz testi ve teslim

- [ ] iPhone 13'te Mac bağlantısı olmadan uçak modu ve yeniden açılışı dene. Model silinmişken arama, düşük riskli kaynaklı sonuç, kapsam dışı sorgu ve kritik sorgu akışlarını çalıştır.
- [ ] Arka plan, bellek baskısı, bozuk DB/model ve disk doluluğu testlerini yap. Hata durumunda arayüzün yanıt verdiğini ve önceki geçerli verinin korunduğunu doğrula.
- [ ] Instruments ile en az 20 sorguda ilk token, token/sn, tepe RAM, arama p95 ve kurulu/geçici boyutu ölç. Soğuk ve sıcak açılışları kaydet. iOS, model ayarları, GGUF hash'i ve llama.cpp sürümünü rapora ekle.
- [ ] Ölçümleri hedeflerle karşılaştır. Arama p95 < 300 ms, AI tepe RAM ≤ 1,5 GB ve kurulu AI demosu yaklaşık 600 MB.
- [ ] README'ye imzalama, GGUF/DB hazırlığı, uçak modu testi, ekran görüntüleri, ölçümler ve sınırlamaları ekle. Model, araç ve veri lisanslarını kaydet.
- [ ] Kabul testleri geçince `v0.1.0-ios-prototype` etiketini oluştur. App Store yayını prototip teslimine dahil değildir.

## Prototip sonrası

Cihaz ölçümlerine göre Zstd, 1B model karşılaştırması, 1.000+ makale, imzalı modüler paketler, ek diller, çevrim dışı GPS/haritalar, vektör arama ve sonraki platformları değerlendir. Flutter, Android, masaüstü CLI, ortak C++ iş mantığı, otomatik paket mağazası ve model eğitimi mevcut sprint kapsamı dışındadır.

## İlerleme günlüğü

| Kapsam | Sonuç | Kanıt |
| --- | --- | --- |
| Rev. 0.1 | Depo ve CLI başlangıcı | `main`, `origin` ve GPLv3 lisansı incelendi. Apple Clang ile Debug ve Release derlendi, her profilde üç CTest kontrolü geçti. |
| Rev. 0.3 | iOS prototip planı güncellendi | Aşama 0 açık. Fiziksel cihaz açılışı henüz doğrulanmadı. Brain CLI bu oturumda erişilebilir değildi. |
| Rev. 0.3 | SwiftUI iskeleti ve kütüphane başlangıcı | Beş sekme, SQLite FTS5 ve üç Türkçe geliştirme örneği eklendi. Aşama 2–3 kabul ölçütleri, cihaz testleri ve kullanıcı akışı doğrulamaları açık. |
| 0 | Xcode hazırlıkları tamamlandı | Paylaşılan BiTech şeması, otomatik imzalama, iOS 17.0 hedefi ve ortam bilgisi kaydedildi. Apple Team bekliyor. Bu turda derleme, test ve cihaz çalıştırması yapılmadı. |
| 1–5 | Model dosyası yönetimi ve yerel kaynaklı asistan | SHA-256 doğrulamalı GGUF aktarımı, 10 örnekli SQLite DB ve alıntı odaklı asistan eklendi. Yerel çıkarım, yayın içeriği ve cihaz doğrulamaları açık. Bu turda test çalıştırılmadı. |
| 6 | Teslim kaydı hazır | [iOS prototip teslim kaydı](docs/ios-release.md) oluşturuldu. Ölçüm, cihaz kabulü ve etiket açık. |
| 1–5 | llama.cpp ve kaynaklı seçim | b9180 iOS XCFramework yerel olarak kuruldu ve Xcode hedefinde, paket SHA-256 değeri doğrulandı. Qwen3 aday numarası seçiyor; pasaj ve atıf SQLite’dan geliyor. 55 Türkçe bilgi yazısı ve kaynak manifesti eklendi. Test, derleme ve cihaz çalıştırması ertelendi. |
| 0–1 | iPhone hazırlığı ve GGUF dosyası | Geçerli Apple Team yerel Xcode ayarına bağlandı. iPhone 13, iOS 27.3 ile Mac’e eşleştirildi. Geliştirici Modu açık ve cihaz BiTech hedefleri arasında. Qwen3 Q4_K_M indirildi ve dosya boyutu/SHA-256 doğrulandı. [Aktarım ve kurulum notları](docs/iphone-13-setup.md). |
| 0–1 | Uygulama ve model iPhone’a kuruldu | İmzalı Debug derlemesi, iOS 27.3 cihazına `com.sopwit.BiTech` olarak kuruldu. Qwen3 Q4_K_M, uygulamanın etkin model yoluna kopyalandı. Uygulama başlatılmadı ve test çalıştırılmadı. |
| 3, 5 | Kategori, AI tercihi ve çevrim dışı hazır durumu | Kategori seçimi listeye ve SQLite FTS aramasına uygulandı. Yerel AI anahtarı kalıcı, kapalıyken model çağrısı atlanıyor. Ana sayfa hazır durumunu yerel DB ve indeks okumasına göre gösteriyor. Yeni değişiklikler bu turda derlenmedi, test edilmedi veya cihaza kurulmadı. |
| 0, 2–5 | Build 2 iPhone’a kuruldu | Apple Development güven onayını kullanıcı tamamladı. Kategori, kalıcı AI tercihi, çevrim dışı durum, pasaj şeması ve onaylı kart okuyucusu içeren imzalı güncelleme iPhone 13’e kuruldu. Önceki active.gguf dosyası veri kapsayıcısında kaldı. 20 arama senaryosu hazırlandı, test ve ilk açılış yapılmadı. |
| 2–5 | Kategori ağacı ve kategoriye göre kaynak araması | İki ana kategori ve yedi alt kategori SQLite paketine eklendi. Kütüphane ile Asistan seçilen kapsamı kullanıyor. Build 3 derlendi ve iPhone 13’e kuruldu, GGUF dosyası korundu. Build 2 ilk açılışı kullanıcı tarafından sorunsuz bildirildi. Build 3 test edilmedi veya başlatılmadı. |
| 2–4 | Bölüm kaynakları ve doğrulanmış özetler | Bölüm bağlantıları, başlık ve cümle sınırlarını koruyan pasaj üretimi, kimlik ve SHA-256 doğrulamalı alıntı özetleri eklendi. Build 4 derlendi ve iPhone 13’e kuruldu. GGUF dosyası korundu. Uygulama başlatılmadı ve test çalıştırılmadı. |
| 2–5 | Çevrimdışı bilgi kütüphanesi ve MediaWiki hattı | Sekiz ana kategori, 100 yazı, 104 pasaj ve 71 kaynak kaydı tek knowledge.db paketinde. 45 Türkçe Vikipedi girişi editoryal seçim sonrası eklendi. Paket 286.720 bayt. Build 5 iPhone 13’e kuruldu, GGUF korundu. Kritik kart onayı ve uçak modu doğrulaması açık. Uygulama başlatılmadı ve test çalıştırılmadı. |
| 2–5 | Afet odaklı kaynak dizini | Önceki paketteki 79 kapsam dışı yazı kurulu kütüphaneden çıkarıldı. AFAD, Türk Kızılay ve Sağlık Bakanlığı için 8 kurum bağlantısı eklendi, 21 ilgili konu yazısı kaldı. Dört kritik kart yalnız geliştirme taslağında. Build 6 iPhone 13’e kuruldu ve GGUF korundu. Uygulama başlatılmadı, test yapılmadı. |
| 0–5 | Tüm bileşenler derlendi | `build_db.py` paketi 21 konu yazısı, 8 kurum bağlantısı ve 29 pasajla doğrulandı. CLI Debug ve Release derlendi, üçer CTest kontrolü geçti. iOS Simulator Debug ve cihaz Release derlemeleri imzasız olarak derlendi. Cihaz testi, ölçüm ve kabul doğrulaması yapılmadı. |
| 1, 4–5 | Model kullanımı görünür | Asistan AI durumunu, Qwen3 kullanılan özeti ve modelin çağrılmadığı veya başarısız olduğu geri dönüşleri ayrı gösteriyor. CC BY-SA Vikipedi adaylarının kısa pasajları kaynak seçimine dahil. Build 7 iPhone 13’e kuruldu ve GGUF korundu. Uygulama açılmadı, test çalıştırılmadı. |
| 1, 4–5 | Kaynaklarla Türkçe üretim | Qwen3 doğrulanmış Vikipedi pasajlarından en fazla iki Türkçe iddia üretiyor. Geçersiz kaynak ve yeni sayı uygulama düzeyinde eleniyor. Ayrı bir Qwen3 geçişi iddia desteğini değerlendiriyor. Kaynak ve dayanak pasaj ekranda açılabilir. Build 8 iPhone 13’e kuruldu, GGUF korundu. Uygulama başlatılmadı ve test çalıştırılmadı. |
| 1, 4 | Model çağrısı hata bildirimi ve geri dönüş | iPhone’daki GGUF geri okunarak beklenen 484.220.320 bayt ve SHA-256 ile eşleştirildi. Küçük giriş batch’leri, üretim ve doğrulama için ayrı bağlamlar, CPU geri dönüşü ve aşamaya özel hata mesajları eklendi. Build 9 kuruldu. Uygulama açılmadı ve çıkarım sorununun giderildiği henüz cihazda doğrulanmadı. |
| 1–5 | Qwen3 1.7B, genişletilmiş kütüphane, güvenlik ve gizlilik | Önerilen model `Qwen3-1.7B-Q4_K_M.gguf` (1.107.409.472 bayt) sürümüne yükseltilip iPhone 13’e aktarıldı. `knowledge.db` şema v2 (`db_metadata`, deterministik `built_at`, `ANALYZE`/`VACUUM`) ile 9 kök / 22 toplam kategori, 603 kayıt (595 konu yazısı + 8 kurum), 719 pasaj (682 FTS5 satırı; `stories` FTS dışıdır) ve 574 kaynak olarak üretildi. 151 tıbbi/alakasız Vikipedi maddesi temizlendi. `LibraryImages/manifest.json` DB ve diskle senkronize edildi (349 eşleşmiş başlık, 311 tekil dosya, 0 ölü/sahipsiz). `SafetyRouter` yanlış pozitifleri düzeltildi, `urn:` ölü bağlantıları gizlendi, `PrivacyInfo.xcprivacy` eklendi. `evaluate_retrieval.py` 54/54 geçti; fiziksel cihaz ölçüm raporu ve Simulator XCTest çalışması hâlâ açık. |
| 4–5 | Güvenlik yönlendirmesi ve acil kart akışı | `SafetyRouter` kritik ve belirsiz yüksek riskli sorguları model çağrısından önce yakalıyor. Kritik konu bölgeye uyan onaylı kartla eşleşirse Asistan `emergencyCard` olarak kartı gösteriyor; kart yoksa veya sorgu belirsizse güvenli yardım yönlendirmesi dönüyor. 27 yönlendirme/kart eşleşme kontrolü geçti. Build 10 Simulator Debug ve cihaz Release imzasız derlendi; cihaz testi yapılmadı. |
| 2–5, CI | *(Tarihsel)* Retrieval ve regresyon testleri | O tarihteki CI sayaçları 147 konu yazısı, 8 kurum bağlantısı, 159 pasaj, 126 kaynak ve 0 karttı; 20/20 etiketli arama senaryosu geçti (güncel: 603/8/719/682/574 ve 54/54). `BiTechTests` hedefi SafetyRouter, RAGEngine, KnowledgeStore ve bilgi paketi regresyonlarını içeriyor. |
| 5 | Arayüz ve gezinme sadeleştirildi | Sekmeler Ana Sayfa, Asistan ve Acil Bilgi olarak üçe indirildi; Ayarlar Ana Sayfa araç çubuğundan açılıyor. Kütüphane ayrı sekme yerine Ana Sayfa araması ve kategori kartlarından açılan ekran oldu. Ana Sayfa durum kartı, arama alanı ve kategori ızgarasıyla yenilendi; Asistan boş durumu öneri düğmeleri kazandı, acil kart yanıtı sohbet içinde sade gösteriliyor. Simulator Debug derlemesi (`build`) başarılı; cihaz doğrulaması yapılmadı. |
| 5 | Acil Bilgi ekranı yenilendi | 112 araması kırmızı öne çıkan kartla, onaylı rehberler ve resmî kurum kaynakları gruplu kartlarla gösteriliyor; boş rehber durumu yönlendirici metinle açıklandı. Onaylı acil kart ayrıntısı başlık, içerik, kaynak bilgileri ve yayıncı bağlantısı olarak yeniden düzenlendi. Simulator Debug derlemesi (`build`) başarılı; cihaz doğrulaması yapılmadı. |
