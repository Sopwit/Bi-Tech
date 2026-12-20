# Bi-Tech Türkçe bilgi yazıları

`knowledge.tsv`, temel fizik ve biyoloji üzerine 55 kısa Türkçe bilgi yazısı içerir. Satırlardaki bölüm numaraları aşağıdaki baskılara aittir. Bi-Tech metinleri özgün, kısa kavram özetleridir. Kaynak kitap bölümleri, alıştırmalar ve görseller pakete kopyalanmaz. Uygulama özetleri ve kaynak kaydını çevrim dışı gösterir.

| Kod | Kaynak |
| --- | --- |
| physics | Paul Peter Urone ve Roger Hinrichs. OpenStax, *College Physics 2e*, 2. baskı. [Kitap ve atıf bilgileri](https://openstax.org/books/college-physics-2e/pages/preface) |
| biology | Mary Ann Clark, Matthew Douglas ve Jung Choi. OpenStax, *Biology 2e*, 2. baskı. [Kitap ve atıf bilgileri](https://openstax.org/books/biology-2e/pages/preface) |

OpenStax temelli `knowledge.tsv` arşiv özetleri [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) koşullarıyla dağıtılır. Uygulama kodunun GPLv3 lisansı ayrıdır. OpenStax temelli pasaj gövdeleri model girdisine eklenmez. Cihazdaki model, SQLite kimliği ve hash’i doğrulanmış CC BY-SA 4.0 Vikipedi pasajlarından en fazla iki kaynaklı Türkçe iddia oluşturur. Atıf numarası ve yeni sayı denetimlerinden sonra ikinci bir model geçişi iddiaların kaynak desteğini değerlendirir. Yanıtta değiştirilmeden gösterilebilen dayanak pasaj ve kaynak bağlantısı bulunur.

## Vikipedi ve yeniden üretilebilir veri paketi

`wikimedia-general.json`, Türkçe Vikipedi’den seçilen 92 genel bilgi girişinin editoryal anlık görüntüsüdür. Her giriş için sabit revizyon bağlantısı, katkı geçmişi, revizyon ve edinim tarihi, lisans ve metinde yapılan değişiklikler saklanır. Bu girişler [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) koşullarıyla sunulur. [Wikimedia yeniden kullanım koşulları](https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use)

1. `tools/wiki-topics.tsv` listesine konu, kategori ve gerekirse üçüncü sütunda `wikibooks` proje anahtarı ekle. Bu liste genel bilgi içindir.
2. `python3 tools/fetch_wikimedia.py --output /tmp/bitech-candidates.json` komutuyla adayları indir. Adaylar `pending` durumunda çıkar.
3. Editoryal kontrolde konuyu, metni, lisansı ve revizyonu incele. Genel bilgi paketine uygun bulunanları `wikimedia-general.json` dosyasına `editorial` durumuyla ekle. Tıbbi veya kritik müdahale metinlerini bu pakete alma.
4. `python3 tools/build_db.py` ile `BiTech/knowledge.db` üret. Üretici yalnızca `library-scope.json` kapsamındaki yazıları paketler. Başlıkları ve metinleri tekilleştirir, kaynakları ayrı tabloda saklar ve pasajlar için FTS5 indeksi üretir. Bu adım internet gerektirmez.

## Kategori ve içerik durumu

| Kategori | Toplam kayıt |
| --- | ---: |
| İlk yardım | 8 |
| Doğal afetler | 90 |
| Hayatta kalma | 96 |
| Genel güvenlik | 49 |
| Afet hazırlığı | 70 |
| İletişim | 84 |
| Hijyen ve sanitasyon | 78 |
| Temel teknik bilgiler | 92 |
| Hikâyeler ve okuma | 11 |

Güncel SQLite paketi 55 OpenStax kavram özeti, 465 Türkçe Vikipedi girişi, 39 Bi-Tech pratik Türkçe rehber (`tools/practical-guides.tsv`), 11 özgün okuma metni ve 8 resmî kurum bağlantısını içerir. Toplam **578 kayıt**, **1.637 pasaj**, **844 FTS5 satırı**, **549 kaynak** ve **9 ana / 13 alt kategori** vardır. `PRAGMA user_version = 2` ve `db_metadata` tablosu ile deterministik olarak (`SOURCE_DATE_EPOCH` veya sabit tarih) üretilir. `stories` kategorisi `chunks_fts` indeksinden tamamen hariç tutulur (0 satır). `BiTech/LibraryImages/manifest.json` DB ve diskle senkronizedir (**330** eşleşmiş başlık, **292** tekil dosya, 0 ölü kayıt, 0 sahipsiz dosya). Bu incelemede başlık, kategori ve kaynak dağılımı tarandı. Afet hazırlığına katkısı düşük veya uzman incelemesi gerektiren 30 Vikipedi maddesi yayın kapsamından çıkarıldı. Kaynak anlık görüntüsü depoda korunuyor. Pratik rehberlerde dört hazırlık konusu eklendi ve seçili yüksek etkili ifadeler birincil kaynaklara göre düzeltildi.

[Okuma kitaplığı](reading-library.md) beş öykü, iki deneme, bir gezi yazısı, bir mektup, bir bilim yazısı ve bir anlatının tam metnini içerir. Her birinci seviye başlık bir metnin başlangıcıdır. İçerik uygulama paketine dâhildir ve yerel okuyucuda açılır.

Önerilen cihaz içi model: `unsloth/Qwen3-1.7B-GGUF` (`Qwen3-1.7B-Q4_K_M.gguf`, `1_107_409_472` bayt, SHA-256: `b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897`). Önceki `Qwen3-0.6B-Q4_K_M` dosyası geriye dönük uyumluluk için desteklenmeye devam eder.

AFAD, Türk Kızılay ve Sağlık Bakanlığı için sekiz kurum kaydı `institutional-sources.json` dosyasındadır. Uygulama kısa Bi-Tech açıklaması ve resmî bağlantıyı saklar. Kurum sayfasının metni kopyalanmaz, kaynak dizini kayıtları RAG adaylarına girmez ve resmî sayfaları açmak internet gerektirir. [AFAD ilk yardım dizini](https://www.afad.gov.tr/ilk-yardim), [Türk Kızılay eğitim merkezleri](https://ilkyardim.org.tr/ilk-yardim-egitim-merkezleri.html), [Sağlık Bakanlığı eğitim duyurusu](https://corumism.saglik.gov.tr/TR-380898/ilk-yardim-egitimlerimiz-devam-ediyor---ilk-yardim-hayat-kurtarir.html)

Kritik konuların 12 taslağı `emergency-card-drafts.json` dosyasında `draft_text` içeriğiyle uzman incelemesini bekler. Bu dosya derleme hattının girdisi değildir. Onaylanmış müdahale metni, yetkili uzman incelemesi, kaynak sürümü, yeniden dağıtım izni, bölge ve geçerlilik tarihi tamamlandığında `tools/emergency-cards-approved.json` üzerinden `build_db.py` ile `emergency_cards` tablosuna yüklenebilir. Bu sürümün `emergency_cards` tablosu boştur.

## Uygulama rehberlerinde içerik standardı

39 pratik rehberin tamamı **ne işe yarar, hangi durumda kullanılır, nasıl uygulanır, süre ve takip, sınırlar ve yardım** başlıklarıyla paketlenir. Her başlığın metni [rehber ayrıntılarında](guide-details.tsv) ayrı tutulur. Derleyici bir başlık eksikse, boşsa veya yayınlanmayan bir rehbere aitse bilgi paketini üretmez. Ayrıntılı örnekler ve özgün adımlar mevcut rehber metninden gelir. Kaynak bir süre belirtmediğinde rehber, süreyi etkileyen koşulları veya kontrol anını açıklar.

Pansuman kaydı küçük, kanaması durmuş yüzeysel yaralarla sınırlı bir eğitim özetidir. Ciddi yaralanma sorguları model ve içerik aramasından önce acil yönlendirmeye gider. [NHS küçük kesik ve sıyrık rehberi](https://www.nhs.uk/conditions/cuts-and-grazes/)

Vikipedi ve OpenStax girişleri kavram ve arka plan okumalarıdır. Bunlarda kaynaksız süre veya işlem adımı eklenmez. Kurum dizini ve özgün hikâyeler kendi biçimlerini korur. Pratik rehberler birinci elden başvuru için bölümlere ayrılır. Bu editoryal yapı, uzman onaylı acil kart sürecinden bağımsızdır.

## Bölümler ve pasajlar

Makale kayıtları yayıncının ilgili bölüm özetine bağlanır. TSV biçimindeki çok satırlı içerikte `##` ile yazılan başlıklar yerel bölümleri tanımlar. Bir pasaj iki bölüm arasında uzanmaz. Üretici kısa paragrafları korur, uzun paragrafları tamamlanmış cümlelerden yaklaşık 160 kelimelik gruplara ayırır. Tek başına daha uzun olan cümle bütün tutulur. Her pasaj kendi sıra numarası, bölüm adı ve SHA-256 değeriyle kaydedilir. [Fizik kaynak bölümü](https://openstax.org/books/college-physics-2e/pages/16-section-summary) · [Biyoloji kaynak bölümü](https://openstax.org/books/biology-2e/pages/46-chapter-summary)
