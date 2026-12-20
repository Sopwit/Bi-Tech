# Bi-Tech mobil prototip teslim planı

**Teslim adayı** `v0.1.0-ios-prototype`  
**Referans cihaz** iPhone 13, arayüz ve içerik dili Türkçe  
**Başlangıç kaydı** `main` · `9948726` ve geliştirilmekte olan yerel değişiklikler

Bi-Tech, ARK-01’in çevrimdışı bilgi ve asistan yazılımının ilk mobil prototipi. Teslim günü kullanıcı, uçak modundaki iPhone’da kütüphaneyi arayabilmeli, cihazdaki kaynakları açabilmeli, yeterli dayanak bulunan düşük riskli sorulara yerel modelden yanıt alabilmeli ve kritik bir sorguda güvenli yönlendirme görebilmeli.

Bu dokümandaki kutular iş takibi içindir. Bir kutuyu ancak kabul ölçütü karşılandığında işaretle ve kanıtı [iOS prototip teslim kaydına](ios-release.md) ekle. [Proje yol haritası](../ROADMAP.md) uygulamanın gelişim geçmişini, [iPhone hazırlık belgesi](iphone-13-setup.md) kurulum adımlarını içerir.

## Teslim kapsamı ve mevcut durum

| Akış | Başlangıç durumu | Teslimde görülmesi gereken |
| --- | --- | --- |
| Yerel kütüphane | SQLite FTS5 ve kategori gezinmesi mevcut. Pakette 589 yazı, 8 kurum bağlantısı ve 686 pasaj var. Etiketli arama değerlendirmesi 52/52 geçti. | Yeniden açılıştan sonra uçak modunda arama, kategori filtresi, yazı ve kaynak ayrıntısı. Model kurulmadan da çalışmalı. |
| Yerel AI | Qwen3 1.7B Q4_K_M ve llama.cpp entegrasyonu mevcut. Doğrulanmış özet oluşmadığında genel üretim yolu çalışabiliyor. | Görünen her üretilmiş iddia yerel dayanağına bağlanır. Doğrulama başarısızsa kaynak pasajına veya yetersiz kanıt durumuna dönülür. |
| Acil Bilgi | Bölgesel kart okuyucu ve kritik sorgu yönlendirmesi mevcut. Birleşik niyetli bir sorguda düşük risk istisnası kritik yönlendirmeden önce çalışabiliyor. Yerel pakette 0 onaylı kart, geliştirme tarafında 12 taslak var. | Kritik ve belirsiz yüksek riskli sorgular modelden önce yönlendirilir. Geçerli kart varsa gösterilir. Kart yoksa yönlendirme ve yerel kurum dizini akışı doğrulanır. |
| Model yönetimi ve dayanıklılık | GGUF içe aktarma, çıkarımı iptal ve model kaldırma akışları mevcut. | Güncel cihaz derlemesinde temiz kurulum, güncelleme, eksik veya bozuk model, iptal ve depolama hataları doğrulanır. |
| Arayüz ve teslim | Ana Sayfa, Asistan, Acil Bilgi ve Ayarlar mevcut. | Güncel imzalı derleme, gerçek cihaz kanıtı, erişilebilirlik kontrolleri, ölçüm kaydı ve jüri provası tamamlanır. |

## 1. Yanıt güvenliği ve kaynak doğrulaması

| İş | Yapılacak | Kabul ölçütü |
| --- | --- | --- |
| ☐ 1.1 Kritik sorgu önceliği | `SafetyRouter` karar sırasını düzelt. Aynı mesajda eğitsel ifade ile acil belirti bulunduğunda kritik sinyalleri önce değerlendir. Türkçe ek, yazım ve çok cümleli girişleri mevcut kurallarla kapsa. | Kritik ve belirsiz yüksek risk örneklerinin tamamı uygun akışa gider. Düşük riskli eğitim soruları çalışır. Kritik örneklerde iki üretim giriş noktasının da çağrı sayısı sıfırdır. |
| ☐ 1.2 Doğrulama başarısızlığı | `RAGEngine` ve Asistan ekranında doğrulamayı geçemeyen metnin kullanıcıya ulaşan yollarını kapat. Dayanak yeterliyse `groundedSummary`, kaynak mevcutsa `sourceExcerpt`, kaynak yetersizse `insufficientEvidence` kullan. DB erişim hatasında `unavailable` göster. | Geçersiz kaynak, desteklenmeyen sayı veya birim, reddedilen doğrulama, boş model çıktısı ve erişim hatası testlerinde doğrulanmamış metin son yanıtta ya da akış sırasında görünmez. |
| ☐ 1.3 Yanıt ve kaynak bağlantısı | `Answer` sözleşmesini motor ve arayüz için ortak tut. Pasajın kaynağını, revizyonunu ve yerel metnini aynı kimlikle aç. Üretimde aday metin ile doğrulanmış çıktı arasındaki geçişi kontrol et. | Bir iddiadan bağlı pasaj açılır ve metin yerel paketteki yetkili pasajla eşleşir. Kurum web bağlantısının çevrimiçi erişim gerektirdiği ekranda anlaşılır. |
| ☐ 1.4 Regresyon kapsamı | Mevcut SafetyRouter, RAGEngine ve ModelAndEngine testlerine birleşik niyet, model çağrı sayısı, doğrulama reddi ve kullanıcıya gösterilen çıktı kontrollerini ekle. | Mevcut testler ile yeni regresyonlar geçer. En az bir test her iki bilinen sorunu düzeltme öncesinde yakalar. |

**Bağımlılık** 1.1 ve 1.2, yapay zekâlı jüri demosu ve teslim için zorunlu.

## 2. Kütüphane, acil içerik ve model paketi

- [ ] **2.1 Bilgi paketini doğrula.** Aynı girdilerden iki geçici paket üret ve byte düzeyinde karşılaştır. SQLite bütünlüğünü, şema sürümünü, içerik sayımlarını, kaynak kimliklerini, lisans bilgilerini ve görsel manifestini kontrol et. Kategori listeleme ile kategori aramasını aynı içerik üzerinde dene. Hikâyelerin kütüphanede nasıl bulunacağını netleştir ve RAG dışında kalmalarını test et.
- [ ] **2.2 İçerik kabulünü tamamla.** Örnek özet ve rehberleri yerel metin, kaynak adı, revizyon ve lisans bilgisiyle eşleştir. Afet hazırlığı, yön bulma ve haberleşme gibi demo konuları için seçilen içeriklerin yerelde açıldığını doğrula. Kurum dizinini yerel açıklama ve çevrimiçi bağlantı olarak test et.
- [ ] **2.3 Onaylı kart akışını test et.** Test verisiyle uygun bölge, onay durumu, geçerlilik, eksik kaynak, kart bulunamaması ve DB hatası senaryolarını doğrula. Gerçek kart yayınlanacaksa içerik sorumlusu her kart için uzman onayı, uygulanacağı bölge ve dil, kaynak revizyonu, dağıtım izni ve geçerlilik tarihini [içerik manifestindeki](../tools/KNOWLEDGE-SOURCES.md) akışa göre kaydeder. Onaylı kayıtlar CI ve cihaz paketinde doğrulanır.
- [ ] **2.4 Model kurulumunu doğrula.** Resmî olarak seçilen GGUF ile temiz kurulum ve yerinde güncelleme yap. Eksik, bozuk ve uyumsuz dosya, hash uyuşmazlığı, iptal ve yetersiz alanı dene. Başarısız değiştirmede önceki geçerli model korunmalı. Model kaldırıldığında kütüphane kullanılabilmeli. Başarılı modelin kimliğini, dosya boyutunu ve hash’ini teslim kaydına ekle.

**Kart teslim kapsamı** İlk mobil sürüm için güvenli yönlendirme zorunlu. Jüride gerçek ilk yardım kartı gösterimi ancak 2.3’teki içerik onayları tamamlanırsa programa girer. Kart yoksa prova, güvenli yönlendirme ve çevrimiçi kurum bağlantısı etiketini gösterir.

## 3. Uygulama akışları, erişilebilirlik ve çevrimdışı çalışma

Testleri temiz kurulumda ve mevcut uygulamanın üzerine güncellemede yap. Güncelleme sırasında kullanıcı modelinin ve AI tercihinin korunduğunu kontrol et. Uygulamada gerçek bir acil arama başlatmadan bağlantı ve etiket davranışını doğrula.

| İş | Uygulanacak akış | Beklenen sonuç |
| --- | --- | --- |
| ☐ 3.1 Arama | Uçak modu açıkken Wi‑Fi ve Bluetooth’u kapat, Mac bağlantısını çıkar, uygulamayı sonlandırıp yeniden aç. AI kapalıyken “Pusula nedir?” ara, kategori değiştir, yerel kaynağı aç. | Sonuç, filtre ve kaynak ayrıntısı ulaşılabilir. Model ve internet bağlantısı gerekmiyor. |
| ☐ 3.2 Yerel AI | Aynı çevrimdışı koşulda modeli etkinleştir. Önceden doğrulanmış düşük riskli sorgu, eşleşmesiz sorgu, model eksikliği ve kullanıcı iptalini dene. | Doğrulanmış yanıtın dayanağı açılır. Eşleşme yoksa model çağrısı yapılmaz. Eksik modelde kaynak görünür. İptal sonrası geç sonuç yeni isteğin üzerine yazılmaz. |
| ☐ 3.3 Acil Bilgi | Sentetik kritik ve belirsiz yüksek risk sorgularını gir. Acil Bilgi sekmesini hem model kurulu hem model kaldırılmış halde aç. | Çıkarım modeli çalışmaz. Uygun onaylı kart varsa kaynaklı kart görünür. Diğer durumda acil yardım yönlendirmesi ve kurum dizini anlaşılır. |
| ☐ 3.4 Yüklenme, boş durum ve hata | DB ilk yüklemesi, boş kategori, sonuçsuz arama, DB erişim hatası, model aktarımı ve çıkarım hatasını cihazda veya kontrollü test derlemesinde tetikle. | Kullanıcı hangi işlemin sürdüğünü veya neden sonuç göremediğini anlar. Geri dönme, iptal veya yeniden arama yapılabilir. Çökme ve kalıcı yükleme göstergesi görülmez. |
| ☐ 3.5 Erişilebilirlik | iPhone 13 ve bir küçük ekran boyutunda gezin. Büyük Dynamic Type, VoiceOver, fiziksel klavye odağı, dokunma hedefleri, dikey/yatay düzeni kontrol et. | Arama, gönderme, iptal, kaynak ve acil yönlendirme kontrollerine ulaşılır. Odak sırası anlaşılır, metin kesilmez ve temel içerik kaydırılarak okunabilir. |
| ☐ 3.6 Yaşam döngüsü ve gizlilik | Model çalışırken sekme değiştir, arka plana al, yeniden aç ve bellek baskısını dene. Model/veri işlemlerini, varsayılan sohbet geçmişini, logları ve dış bağlantı davranışını kontrol et. | Geçerli model korunur, yeni sorguya engel olan eski iş kalmaz ve varsayılan kullanımda sorgu metni kalıcı kayda veya dış servise gönderilmez. Web kaynağı kullanıcı eylemiyle açılır. |

## 4. Derleme, ölçüm ve sürüm adayı

- [ ] **4.1 Otomatik doğrulama.** Depodaki mevcut lint veya statik denetim adımlarını ve `git diff --check` kontrolünü çalıştır. Bilgi paketi üretimini, veritabanı testlerini, etiketli arama değerlendirmesini ve değişen CLI için CMake/CTest’i çalıştır. Paylaşılan BiTech şemasıyla iOS uygulaması ve test hedeflerini derle, bütün XCTest paketini uyumlu bir Simulator’da veya cihazda çalıştır. CI işlerini kontrol et. Her sonucu gerçekleşen doğrulama biçimiyle kaydet.
- [ ] **4.2 İmzalı gerçek cihaz derlemesi.** Tek bir commit ve build numarası seç. iPhone 13’e imzalı adayı kur ve cihaz kaydına iOS sürümü, DB sürümü, model kimliği ve hash’ini işle. Bu build ile 3. bölümün tamamını çalıştır.
- [ ] **4.3 Cihaz ölçümü.** En az 20 etiketli, düşük riskli sorgu ile arama p95, ilk token, doğrulanmış yanıtın ekrana geliş süresi, token/sn, tepe RAM, kurulu ve geçici depolama boyutunu kaydet. Arama ile çıkarımı ayrı ölç. Soğuk ve sıcak çalıştırmaları ve model ayarlarını belirt. Kritik ve eşleşmesiz sorguların yönlendirme davranışını ayrıca kaydet.
- [ ] **4.4 Hedefleri ölçülen sonuçlarla karşılaştır.** Bu plan Qwen3 1.7B için güncel [teslim kaydındaki](ios-release.md) arama p95 **< 300 ms**, AI tepe RAM **≤ 2,0 GB** ve yaklaşık **1,2 GB** kurulu boyut hedeflerini kullanır. Eski 0.6B değerlerini tarihsel bağlamda tut. Ölçüm hedef dışındaysa nedeni ve kullanıcı etkisini kaydet, gerekli düzeltmeyi yapıp aynı senaryoyu tekrar çalıştır.
- [ ] **4.5 Sürüm kanıtını tamamla.** Başarılı testleri, çözülen blokajları, ürün kapsamını, kullanılan kaynak ve model lisanslarını, kurulum yolunu ve ekran görüntülerini teslim kaydına ekle. Aynı adayla jüri provasını tamamladıktan sonra `v0.1.0-ios-prototype` etiketini oluştur.

## 5. Sunumla hizalama ve jüri provası

- [ ] **Açılış ve kapanış (1, 12).** Mevcut teslimi “ARK-01’in çevrimdışı bilgi ve asistan yazılımının iPhone prototipi” olarak anlat. Ekran görüntülerini doğrulanmış mobil build’den al.
- [ ] **Kullanım ve mimari (4–6).** Uçak modunda yerel arama, kaynaklı düşük riskli yanıt ve kritik sorgu yönlendirmesini göster. “Sıfır halüsinasyon” ve “%80–90 modelsiz yanıt” ifadelerini ölçülen sonuç ve doğrulanmış davranışlarla değiştir. Arşiv boyutu ve model adı için gerçek mobil değerleri kullan.
- [ ] **Donanım ve ürün planı (3, 7–9, 11).** Pi 5 gövdesi, NVMe, fiziksel PTT, 15 telefonluk Wi‑Fi/BT hub, LoRa ve CM5’i bağımsız cihaz fazının hedefleri olarak sun. Donanım BOM’unu ve süreleri tahmin olarak işaretle. Mobil ölçümleri iPhone 13 ve test edilen build ile ilişkilendir.
- [ ] **Pazar (10).** Doğrulanmış görüşme veya pilot verilerini mevcut kaynaklarıyla sun. Adet, fiyat ve gelir projeksiyonlarını varsayım olarak belirt.
- [ ] **Prova.** Aynı cihazda ve aynı build’de şu sırayla tamamla. Uçak modu → AI kapalı yerel arama → yerel kaynak → doğrulanmış AI yanıtı → yetersiz kanıt → kritik yönlendirme. Kart onayı tamamlandıysa kart ve kaynağı da göster. Prova kaydına build numarasını ve varsa tekrarlanabilir hatayı yaz.

## Uygulama sırası ve sorumluluklar

| Sıra | İş paketi | Sorumluluk | Çıkış koşulu |
| --- | --- | --- | --- |
| 1 | Kritik yönlendirme ve kaynak doğrulaması | iOS geliştirme | Bölüm 1 regresyonları geçer. |
| 2 | Paket, GGUF kurulumu ve hata davranışları | iOS geliştirme · içerik | Bölüm 2 doğrulanır. Uzman içerik incelemesi paralel yürüyebilir. |
| 3 | Cihaz akışları ve erişilebilirlik | iOS geliştirme · cihaz testi | Bölüm 3 imzalı adayda geçer. |
| 4 | Ölçüm, jüri provası ve sürüm | Cihaz testi · sunum sorumlusu | Bölüm 4 ve 5 aynı build üzerinde doğrulanır. |

Teslimi kapatmak için imzalı iPhone derlemesinde çevrimdışı arama, kaynaklı yerel yanıt, yetersiz kanıt ve kritik yönlendirme akışlarının hepsi geçmeli. Kritik yönlendirmeyi atlayan sorgu, doğrulanmamış model metni, veri kaybı veya temel akışta çökme açıkken aday etiketlenmez.

## Mobil prototip sonrası

| Aday | Başlama koşulu | Gösterilecek kanıt |
| --- | --- | --- |
| Türkçe sesli giriş ve okuma | Metin akışı cihazda kararlı, mikrofon ve ses kapsamı belirli. | Uçak modunda transkripsiyon, kullanıcının metni onaylaması, yerel okuma ve gürültülü ortamda yazıyla devam edebilme. |
| Çevrimdışı harita | Bölge, veri lisansı, depolama bütçesi ve paket güncelleme yöntemi belirli. | Seçili bölgede uçak modunda harita, doğrulanmış toplanma noktası kaynağı ve veri tarihi. |
| Fotoğrafla rehber arama | Telefon kamerası akışı, yerel model bütçesi ve izinler doğrulanmış. | Düşük riskli bir nesne için ilgili yerel rehberi açma. Belirsiz veya kritik görüntüde güvenli yönlendirme. |
| Kurumsal içerik paketi | Pilot kurum, onay süreci ve veri sorumlusu belirli. | Kaynaklı, sürümlü ve bütünlüğü doğrulanabilen paket. Başarısız güncellemede önceki pakete dönüş. |
| Bağımsız ARK-01 istasyonu | Mobil prototipten öğrenilen içerik ve kullanılabilirlik gereksinimleri kaydedilmiş. | Pi üzerinde çalışan ayrı teslim ve gerçek Wi‑Fi eşzamanlı kullanıcı, pil, ısı, kamera ve LoRa ölçümleri. |
