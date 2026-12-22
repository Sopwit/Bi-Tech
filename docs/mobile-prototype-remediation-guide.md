# Bi-Tech mobil prototip düzeltme rehberi

Başlangıç noktası `e0bbda8` ve `v0.1.0-ios-prototype`. Bu rehber iOS ve Android denetimindeki bulguları uygulama adımlarına ve kabul ölçütlerine dönüştürür.

## Uygulama sırası

| Sıra | İş | Tamamlanma ölçütü |
| --- | --- | --- |
| 1 | iOS regresyon testlerini düzelt ve yayına CI koşulu ekle | Yayın etiketi, üç CI işinin de geçtiği commit’i gösterir. |
| 2 | Asistanın varsayılan davranışını ve acil yardım yönlendirmesini düzelt | Rehber sorusu doğru bölümü gösterir. Acil ve belirsiz yüksek riskli sorular model çağırmaz. |
| 3 | Android kütüphanesinin güncellenmesini ve arama listesini düzelt | Yerinde uygulama güncellemesi yeni içeriği açar. Her makale aramada bir kez listelenir. |
| 4 | Model kurulumunu sağlamlaştır ve Android motorunu paketle | İndirme ve değiştirme hatalarında etkin model korunur. Dağıtılan APK cihazda çıkarım yapar. |
| 5 | Genel kütüphanedeki içerik açıklarını kapat | Kalan kayıtların her biri içerik türüne göre incelenir ve kaynaklarıyla birlikte doğrulanır. |
| 6 | Yeni derlemeleri fiziksel cihazlarda kabul testinden geçir | Commit, derleme numarası, bilgi paketi sürümü ve kabul sonuçları kayda girer. |

## 1. iOS regresyon testleri ve yayın akışı

[KnowledgeStoreTests.swift](../BiTechTests/KnowledgeStoreTests.swift), [ci.yml](../.github/workflows/ci.yml), [release.yml](../.github/workflows/release.yml).

1. Arama testi `retrieval-cases.tsv` dosyasını tek kaynak olarak kullansın. Başlığı, boş olmayan vaka listesini ve her satırın alanlarını doğrulayarak tüm vakaları çalıştırsın. Sabit `75` denetimini kaldır. Eksik veya hatalı test kaydında sorguyu belirten bir hata üret.
2. Okuma testi, **Karanlıkta bir fener** metnindeki diyaloğu tipografik tırnak biçiminden bağımsız doğrulasın. Başlık, tam metnin varlığı ve hikâyenin RAG sonuçlarında çıkmaması kontrollerini koru.
3. Pasaj bütünlüğü testinde değiştirilmesi amaçlanan pasajı kimliğiyle seç. Aynı pasajın temiz veritabanında kabul edildiğini ve test kopyasındaki değişiklikten sonra reddedildiğini ayrı ayrı doğrula. Yanlış pasaj ve yanlış makale kimliği kontrollerini koru. İlk üç FTS sonucunun sırasını test önkoşulu olarak kullanma.
4. Yayın iş akışında etiketin commit’ini çöz ve `cli-and-db`, `ios-simulator` ve `android-build` sonuçlarını o SHA için doğrula. Elle tetiklemede de derlemeyi etiketin SHA’sından al. İlk adımda eşleşme yoksa yayını durdur.
5. Paketleri hazırla ve kontrol toplamlarını üret. Bütün işler başarıyla tamamlandıktan sonra yayın ve eklerini yükle. Var olan prototip etiketini taşımadan bir sonraki sürüm adayını etiketle.

**Kabul ölçütü**

iOS XCTest paketinde sıfır hata, diğer iki CI işinde başarı ve yayımlanan paketlerin aynı etiket SHA’sına bağlı olduğuna dair kayıt. Farklı bir SHA için başarılı CI sonucu yayını açamaz.

## 2. Kaynaklı asistan ve acil yardım

[iOS RAGEngine](../BiTech/RAGEngine.swift), [iOS uygulama ayarları](../BiTech/BiTechApp.swift), [Android RAGEngine](../apps/android/app/src/main/java/com/sopwit/bitech/RAGEngine.kt), [Android uygulama ayarları](../apps/android/app/src/main/java/com/sopwit/bitech/ui/BiTechApp.kt), [Android SafetyRouter](../apps/android/app/src/main/java/com/sopwit/bitech/SafetyRouter.kt).

1. Her iki platformda **Kaynaklı asistan** varsayılan olsun. Mevcut `strictGroundedOnly = false` değeri eski varsayılandan gelmiş olabilir. Kullanıcı daha önce bu seçimi bilinçli olarak kaydetmişse koru. Seçimin kaynağı bilinmiyorsa ilk yeni oturumu kaynaklı aç ve genel sohbeti açık tercihle sun.
2. Sorguyu önce güvenlik yönlendiricisinden geçir. Sonra yerel aramayı yap. İlk uygun sonuç pratik rehberse amaç, kullanım, uygulama, süre ve sınırlar başlıklarından soruyla ilgili olanları yerel metinden göster. Karttan tam metne bağlantı ver. Bu yol model kurulu olsa da aynı çalışsın.
3. Genel bilgi sonucu için yalnızca mevcut kaynak doğrulamasından geçmiş pasajlarla özet üret. Doğrulama reddedilirse yerel alıntıyı göster. Hiç kaynak bulunmazsa kaynaklı modda bunu açıkça bildir ve model çağırma. Açıkça seçilmiş genel sohbet modunun çıktısını kütüphane kaynaklı yanıtla karışmayacak şekilde etiketle.
4. Testlerde iOS ve Android için aynı örnekleri kullan. `Pansuman ne kadar sürer?` **Süre ve takip** bölümünü, `Pansuman neden yapılır?` **Ne işe yarar?** bölümünü döndürsün. `Kuantum kromodinamiği nedir?` denetlenen bilgi paketinde eşleşme bulunmadığında kaynak yok durumuna düşsün. Her üç akışta da model çağrısı sayısını doğrula.
5. Android’de tüm bilinmeyen bölgelere düşen sabit acil numarayı kaldır. Doğrulanmış ülke ve hizmet eşlemesini kaynak ve gözden geçirme tarihiyle tek veride tut. Asistan ve Acil Bilgi ekranı bu veriyi kullansın. Cihaz bölgesini kesin fiziksel konum kabul etme. Belirsiz bölgede yerel acil hizmete ulaşma mesajı göster. Örnek bölge ve hizmet eşlemelerini resmî kaynaktan doğrula. [Güney Kore resmî afet güvenliği kaynağı](https://eng.safekorea.go.kr/safekorea-eng/main.do)
6. Onaylı kart bulunmadığında güvenli yönlendirme göster. Taslak kartları uygulamaya alma. İleride kart yayımlanacaksa yetkili inceleme, bölge, kaynak, onay ve son geçerlilik alanları mevcut [acil kart inceleme akışı](tr-emergency-cards-review.md) üzerinden tamamlanmalı.

**Kabul ölçütü**

Rehber, eşleşmesiz soru ve acil yönlendirme senaryoları iki platformda aynı sonuç türünü verir. Acil ve belirsiz yüksek risk senaryolarında model çağrısı sıfırdır. Bilinen, bilinmeyen ve boş bölge uçak modunda ayrı ayrı test edilir.

## 3. Android çevrimdışı bilgi paketi ve arama

[KnowledgeStore.kt](../apps/android/app/src/main/java/com/sopwit/bitech/KnowledgeStore.kt), [BiTechApp.kt](../apps/android/app/src/main/java/com/sopwit/bitech/ui/BiTechApp.kt), [build_db.py](../tools/build_db.py).

1. Paket oluşturulurken `knowledge.db` için şema ve içerik sürümünü mevcut `db_metadata` alanlarından al. Varsa veri paketinin kimliğini küçük bir paket manifestiyle açılışta karşılaştır. Sürüm eşleşiyorsa her açılışta büyük dosyayı kopyalama.
2. Yeni paketi `filesDir` içinde geçici bir dosyaya tam olarak kopyala. Açılabilirlik, beklenen şema/içerik sürümü ve SQLite bütünlüğünü doğrula. Açık yerel bağlantıları güvenli bir noktada kapat ve doğrulanan geçici dosyayı aynı dosya sisteminde atomik olarak devreye al. Aynı anda açılan aramaların yarım kopya ya da kapalı bağlantı görmesini önle. Hata olursa önceki geçerli kopyayı kullan ve tekrar denemeye izin ver.
3. Kütüphane sonuçlarında BM25 sırasındaki her `article_id` için ilk eşleşmeyi koru. `25` sınırını pasajlara uygulayıp sonra tekilleştirme. Benzersiz makale sayısı hedefe ulaşana veya sonuç bitene kadar sırayla tara. Asistanın pasaj sonuçlarında `passage_id` kimliğini ve mevcut pasaj sınırını koru.
4. Arama ekranında yükleniyor, boş, sonuç ve hata durumlarını ayrı göster. Kullanıcıya iç paket yolu göstermek yerine uygulanabilir bir metin ve yeniden deneme sun. İlk desteklenen Android API düzeyiyle güncel bir cihazda FTS5 sorgusunu çalıştır. FTS5 desteği yetersiz çıkarsa paketlenen bir SQLite sürümüyle tekrar doğrula.

**Kabul ölçütü**

Eski APK üzerine yeni APK kurulduğunda uygulama verisi silinmeden yeni içerik sürümü açılır. Kesintiye uğrayan kopyalama eski veriyi bozmaz. `Pansuman` bir kart olarak çıkar ve tam içerik açılır. Eşleşmesiz sorgu boş durum gösterir. FTS5 kontrolü gerçek cihaz veya emülatör üzerinde geçer.

## 4. Android AI motoru ve model dosyası

[Android Gradle ayarları](../apps/android/app/build.gradle.kts), [JNI CMake](../apps/android/app/src/main/cpp/CMakeLists.txt), [iOS ModelStorage](../BiTech/ModelStorage.swift), [Android ModelStorage](../apps/android/app/src/main/java/com/sopwit/bitech/ModelStorage.kt).

1. Android CI ve yayın derlemelerine sabitlenmiş bir `llama.cpp` kaynak revizyonu, uyumlu NDK ve CMake ekle. Mevcut iOS `b9180` revizyonunu başlangıç adayı olarak doğrula. `-PLLAMA_CPP_DIR` doğru kaynak dizinine işaret etsin. Derleme sonunda her hedef ABI için `libbitech_llama.so` ve dinamik bağlantı gerektiren kütüphanelerin APK’da bulunduğunu denetle.
2. Ayarlar, motor yüklenemediğinde **İndir** ve **GGUF seç** seçeneklerini kapatsın ve sebebi kullanıcı dilinde açıklasın. Arama, okuma ve Acil Bilgi kullanılabilir kalsın. Motor varken de modelin etkinleşmesi ve yerel çıkarım ayrı ayrı doğrulansın.
3. Devam ettirilen indirmede `206 Content-Range` başlangıcını geçici dosyanın boyutuyla karşılaştır. `200` gelirse geçici içeriği sıfırdan yaz. Ağ kesilmesinden kalan geçerli kısmi dosyayı koru. Başlangıç, boyut veya bütünlük doğrulaması geçmeyen geçici dosyayla yeniden denemeyi kilitleme. Model etkinleşmeden önce beklenen boyut, GGUF başlığı ve SHA-256 doğrulansın.
4. Android’de yeni modeli doğruladıktan sonra aynı dosya sisteminde atomik olarak devreye al. Eski `active.gguf` dosyasını önceden silme. Etkin model yolu ve model seçimi kaydı tutarlı güncellensin. Model değiştirme sırasında süren çıkarımı iptal et veya dosya değişimini çıkarım sonuna ertele.
5. Arka plan desteği bir teslim şartıysa uygulama arka plana alındığında ve yeniden açıldığında gerçek cihazda doğrula. Yeniden açınca kaldığı yerden indirme ile uygulama askıdayken devam etme durumlarını ayrı test et.

**Kabul ölçütü**

Yayımlanacak APK, hedef Android cihazda yerel motoru yükler ve uçak modunda düşük riskli bir sorguya yanıt üretir. Ağ kesintisi, yanlış byte aralığı, bozuk geçici dosya, iptal, yetersiz alan ve etkinleştirme hatasından sonra yeniden deneme mümkündür. Hatalı model mevcut doğrulanmış modeli kaybettirmez.

## 5. Kütüphane içeriğini türüne göre tamamla

[practical-guides.tsv](../tools/practical-guides.tsv), [guide-details.tsv](../tools/guide-details.tsv), [library-editorial.tsv](../tools/library-editorial.tsv), [reading-library.md](../tools/reading-library.md), [retrieval-cases.tsv](../tools/retrieval-cases.tsv).

1. Güncel veritabanını kaynak başlıklarıyla eşleştirerek envanter çıkar. Doğrulanan 578 kayıt içinde 520 genel makale, 39 pratik rehber, 11 okuma kaydı ve 8 kurum bağlantısı var. 520 genel makalenin 378’i `library-editorial.tsv` ile eşleşiyor. Kalan 142 genel makaleyi inceleme listesine al. Bunların 71’i su ve çevre, 71’i barınak ve ekipman kategorisinde. Pratik rehberleri kendi kaynak dosyalarından değerlendir. Her adayın var olan tam metnini okuyup açıklarını kaydet. Yeterli olanlara gerekçesiyle incelendi durumu ver.
2. İçeriği türüne göre geliştir. Pratik rehberde **amaç, hangi durumda, nasıl, süre ve takip, sınırlar** bölümlerini kullan. Kavram yazısında mekanizma, somut örnek, ilgili kavramlardan ayrım ve yaygın yanlış anlamaları ele al. Referans kaydında hangi soruyu çözdüğünü, nasıl okunacağını ve bir örneği ver. Hikâyede bütünlüklü bir tam metin ve okunabilir paragraf akışı koru. Kurum bağlantısında kapsamı, bölgeyi ve kaynağın ne için kullanılacağını açıkla.
3. Kaynak, lisans ve değişiklik bilgisini koru. Sağlık ve afet içeriklerinde kaynak metnin desteklemediği süre, miktar veya talimat ekleme. Uzman onayı gereken acil kartı editoryal rehber olarak yayımlama.
4. Her içerik grubu için arama örnekleri ekle. Doğru kayıt, doğru bölüm ve eşleşmemesi gereken bir soru seç. Yeni içeriği yayın öncesi kaynak ve atıf denetiminden geçir. Hikâyeler okuma rafında kalmalı ve asistan indeksine girmemeli.

**Kabul ölçütü**

Envanterde her kayıt için inceleme durumu ve kaynak belli. Gerekli eksikler tamamlanmış. Kullanıcı rehberde sorusuna karşılık gelen bölümü bulabiliyor ve bağlantı olmasa da tam metni açabiliyor.

## 6. Doğrulama ve fiziksel cihaz teslimi

Önce veri ve CLI kontrollerini depo kökünden çalıştır.

```sh
python3 tools/build_db.py
python3 -m unittest tools/test_build_db.py
python3 tools/evaluate_retrieval.py
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

iOS için gerçek bir simülatör kimliğiyle `xcodebuild ... test` çalıştır veya ilgili SHA’nın GitHub Actions XCTest sonucunu kullan. `build-for-testing` yalnızca derleme kanıtıdır. Android için güncel CI’daki `testDebugUnitTest` ve `assembleDebug` adımlarına `lintDebug` ve cihaz/emülatör testi ekle. Native motor destekli yayın paketinin doğrulamasını ayrıca kaydet. [Mevcut test iş akışı](../.github/workflows/ci.yml)

| Fiziksel cihaz senaryosu | Beklenen sonuç |
| --- | --- |
| Önceki sürümün üstüne güncelleme | Yeni derleme ve bilgi paketi sürümü açılır, mevcut ayarlar ve okuma konumu korunur. |
| Uçak modunda soğuk açılış | Ana Sayfa yüklenir. Okuma rafı, kütüphane ve Acil Bilgi açılır. |
| Ana Sayfa → Hikâyeler ve Okuma → kitap | Kitap çevrimdışı açılır. Yazı boyutu ve tema çalışır, tekrar açıldığında kayıtlı konum geri gelir. |
| Kütüphane → `Pansuman` → ayrıntı | Tek makale kartı görünür. İlgili bölüme ve tam metne ulaşılır. |
| Asistan → rehber, kaynak yok ve acil yönlendirme | Her sorgu beklenen yanıt türünü verir. Model kapalı, kurulu ve kullanılamaz durumları ayrı denenir. |
| Model indir, kes, yeniden başlat, değiştir | İlerleme ve hata durumları anlaşılır, geçerli model korunur, Android APK çevrimdışı çıkarım yapar. |
| Yükleme, boş sonuç, hata, klavye ve farklı ekran boyutu | Eylemler görünür ve odak sırası tutarlı. Büyük yazı, VoiceOver/TalkBack ve dar ekran düzeni fiziksel cihazda veya simülatörde denenir. |

iPhone’a imzalı yeni derlemeyi yükle ve mevcut build `11` değerinden farklı bir `CURRENT_PROJECT_VERSION` kullan. Android APK için de `versionCode` değerini artır ve aynı imzayla güncelleme yolunu doğrula. Sürüm kaydına commit SHA, uygulama sürümü ve derleme numarası, `content_version`, cihaz ve işletim sistemi, CI bağlantısı, test sonucu ve paket kontrol toplamını ekle. [iOS teslim kaydı](ios-release.md)
