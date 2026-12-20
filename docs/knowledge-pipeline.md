# Bilgi Paketi ve Görsel Üretim Hattı

Uygulamadaki çevrim dışı bilgi paketi (`BiTech/knowledge.db`) ve görsel manifesti (`BiTech/LibraryImages/manifest.json`) sürüm kontrolündeki kaynak dosyalardan tekrarlanabilir (deterministik) biçimde üretilir.

## Kaynak dosyalar (`tools/`)

| Dosya | Açıklama | Kayıt sayısı |
| --- | --- | --- |
| `knowledge.tsv` | OpenStax *College Physics 2e* ve *Biology 2e* özetleri (`CC BY-NC-SA 4.0`) | 55 |
| `wikimedia-general.json` | Kürasyonu yapılmış Türkçe Vikipedi girişleri (`CC BY-SA 4.0`) | 465 |
| `practical-guides.tsv` | Bi-Tech pratik hayatta kalma ve afet hazırlığı rehberleri | 39 |
| `library-editorial.tsv` | Makale ayrıntısında gösterilen özgün örnek ve uygulama notları, FTS ve model bağlamının dışında kalır. | 378 |
| `guide-details.tsv` | Her pratik rehber için amaç, kullanım koşulları, uygulama, süre ve sınırlar | 39 |
| `reading-library.md` | `Hikâyeler ve Okuma` rafı özgün Türkçe tam metinleri | 11 |
| `institutional-sources.json` | AFAD, Türk Kızılay ve Sağlık Bakanlığı resmî kurum dizini bağlantıları | 8 |
| `library-scope.json` | Kategori eşlemesi ve yayın kapsamı filtreleri | — |
| `emergency-card-drafts.json` | Geliştirme amaçlı acil kart taslakları (pakete **alınmaz**) | 12 taslak |

Toplam: **578** kayıt (`570` makale + `8` kurum bağlantısı), **1.637** pasaj (756 Bi-Tech örneği ve uygulama notu dâhil) (`844` `chunks_fts`, `0` `stories` FTS satırı), **549** kaynak.

## Deterministik DB üretimi (`tools/build_db.py`)

```sh
SOURCE_DATE_EPOCH=1797724800 python3 tools/build_db.py
```

- Geçici dosyada üretir, `ANALYZE` ve `VACUUM` çalıştırır, ardından `BiTech/knowledge.db` konumuna atomik olarak taşır.
- `PRAGMA user_version = 2` ve `db_metadata` tablosunu yazar (`schema_version`, `content_version`, `built_at`, `source_manifest_sha256`, tablo sayımları).
- `content_version` sabit tarih yerine `YYYY-MM-DD-<manifest_sha8>` (veya `BITECH_CONTENT_VERSION`) olarak türetilir.
- Yinelenen başlık/gövde varsa üretim sonunda raporlar (`0 skipped duplicates`).
- `category == "stories"` satırlarını `articles` ve `chunks` tablolarına yazar ancak **`chunks_fts` tablosuna eklemez**.

## Görsel manifesti ve atıf zenginleştirme

`BiTech/LibraryImages/` altında **292 tekil görsel** ve **330 başlık eşlemesi** bulunur (`0` ölü kayıt, `0` sahipsiz dosya).

```sh
python3 tools/enrich_image_manifest.py
```

Bu script `tr.wikipedia.org` `pageimages` API'si ve `commons.wikimedia.org` `extmetadata` API'si üzerinden her başlık için gerçek `license`, `author`, `file_page_url` ve `license_url` alanlarını doldurur (**330/330** eşleşme).

## Arama iyileştirmeleri

- **Türkçe kök indirgeme (`turkishStem`):** Ek almış soruları (`pusulayı`, `barınağı`, `yakcam`) kökleriyle eşleştirir.
- **`AND` → `OR` + önek geri dönüşü:** Önce tüm terimlerle `AND` araması yapar; eşleşme yoksa kök + önek `OR` aramasına geçer.
- **"Nasıl yapılır?" önceliği (`isHowToQuery`):** `nasıl`, `yakcam`, `yapcam`, `kurcam`, `kullancam`, `tarif`, `adım adım` içeren sorularda `Bi-Tech Özgün Rehber` kayıtları ansiklopedik `"Nedir?"` maddelerinin önüne alınır.
- **Okuma rafı ayrımı:** `stories` kategorisi `StoryReaderView` üzerinden çevrim dışı açılır; `searchPassages` ve `chunks_fts` dışında tutulur.

## Onaylı acil kart ekleme kuralı

Onaylı kartlar `tools/emergency-cards-approved.json` dosyasına yalnızca şu alanların tamamı doğrulandığında eklenir: `topic`, `language`, `region`, `approved_text`, `source`, `source_url` (`https`), `source_revision`, `license`, `reviewer`, `reviewed_at` (`YYYY-MM-DD`), `expires_at` (`YYYY-MM-DD`), `review_status` (`approved`). Geçersiz tarih biçimi üretim sırasında reddedilir.
