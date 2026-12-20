# Mimari Genel Bakış

Bi-Tech, ağ bağlantısı olmadan çalışan bir SwiftUI iOS uygulaması ve ona eşlik eden bağımsız bir C++20 CLI aracından oluşur. İş mantığı üç temel ilkeye dayanır: **önce güvenlik**, **tek yerel doğruluk kaynağı (SQLite)** ve **modelden bağımsız kullanılabilirlik**.

## Uçtan uca sorgu akışı

```mermaid
flowchart TD
    U["Kullanıcı sorgusu"] --> SR["SafetyRouter.route(query)"]
    SR -- ".emergency(topic)" --> EC["Onaylı bölgesel kart veya güvenli yönlendirme"]
    SR -- ".redirect" --> RD["Güvenli yönlendirme (model çağrılmaz)"]
    SR -- ".lowRisk" --> KS["KnowledgeStore.searchPassages (FTS5)"]
    KS -- "Eşleşme yok" --> IE["insufficientEvidence (model çağrılmaz)"]
    KS -- "Eşleşme var" --> AI{"useAI açık mı?"}
    AI -- "Hayır" --> SE["sourceExcerpt (yerel pasajlar)"]
    AI -- "Evet" --> MODE{"strictGroundedOnly"}
    MODE -- "Kapalı (varsayılan)" --> OPEN["InferenceEngine.generateOpenAnswer (akış + sohbet bağlamı)"]
    MODE -- "Açık (katı mod)" --> VER["verifiedClaims + generateAnswer + 2. geçiş doğrulama"]
    OPEN --> OUT["Yerel model · Kütüphane destekli yanıt"]
    VER -- "Onaylandı" --> GS["groundedSummary (doğrulanmış iddialar)"]
    VER -- "Reddedildi / yetersiz" --> SE
```

## iOS modülleri (`BiTech/`)

| Dosya | Sorumluluk |
| --- | --- |
| `BiTechApp.swift` | Uygulama girişi (`@main`), 3 ana sekme (`Ana Sayfa`, `Asistan`, `Acil Bilgi`), `LibraryView`, `ArticleDetailView`, `SettingsView`, `LicensesView`, `LibraryImageStore` (asenkron + `NSCache`), `AssistantSession` (sekme değişiminde kesilmeyen sohbet oturumu) |
| `StoryReaderView.swift` | `Hikâyeler ve Okuma` rafındaki 11 özgün Türkçe tam metin için ayrı çevrim dışı okuyucu ekranı |
| `KnowledgeStore.swift` | Salt okunur SQLite actor; önbellekli bağlantı (`cachedConnection`), `WITH RECURSIVE` kategori sayımı, Türkçe kök indirgeme (`turkishStem`), `isHowToQuery` pratik rehber önceliği, `verifiedClaims` SHA-256 doğrulaması ve `db_metadata` okuyucusu |
| `SafetyRouter.swift` | 12 kritik konu ve belirsiz yüksek risk kuralları, karışık niyet korumalı `lowRiskExceptions` temizleme, `exactMatchOnlyTerms` ve bölgesel acil kart eşleştirmesi |
| `RAGEngine.swift` | Sorgu yönlendirme, lisans filtresi (`CC BY-SA 4.0` ve `Bi-Tech Özgün Rehber`), sohbet odaklı ve katı kaynak modları |
| `InferenceEngine.swift` | `llama.cpp` b9180 bağlam yönetimi, Metal→CPU geri dönüşü, `llama_set_abort_callback`, canlı token akışı (`onPartial`), 2 geçişli doğrulayıcı ve Türkçe sayı sözcüğü normalizasyonu |
| `ModelStorage.swift` | GGUF dosya içe aktarma (2× boş alan + magic header + SHA-256), `verifyInstalledModel` (`Doğrula` düğmesi), kaldırma ve `stateChangedNotification` meşguliyet bildirimi |
| `PrivacyInfo.xcprivacy` | İzleme ve veri toplama beyanı (`NSPrivacyTracking: false`, `NSPrivacyCollectedDataTypes: []`, `UserDefaults` `CA92.1`) |

## SQLite veritabanı şeması (`user_version = 2`)

Üretilen `BiTech/knowledge.db` salt okunur olarak uygulama paketine gömülür:

- `categories(id, name, parent_id, sort_order)` — 9 ana / 22 toplam kategori ağacı
- `sources(id, publisher, edition, authors, language, license, license_url, source_url, revision, revision_url, history_url, updated_at, retrieved_at, changes)` — 574 kaynak kaydı
- `articles(id, title, body, category_id, source_id, keywords, language, risk, record_type, review_status)` — 603 kayıt (`595` `article`, `8` `directory`)
- `chunks(id, article_id, section, ordinal, body, sha256)` — 719 pasaj (her biri SHA-256 özetli)
- `chunks_fts` — Türkçe küçük harf normalizasyonlu FTS5 sanal tablosu (682 satır; `stories` kategorisi **indekslenmez**)
- `emergency_cards(id, topic, language, region, approved_text, source, source_url, source_revision, license, reviewer, reviewed_at, expires_at, review_status)` — bölgesel ve süresi kontrollü onaylı acil kartlar (şu an `0` kayıt)
- `db_metadata(key, value)` — `schema_version`, `content_version`, `built_at`, `source_manifest_sha256` ve tablo sayımları

## CLI (`apps/cli/`)

`apps/cli/main.cpp` bağımlılıksız C++20 ile derlenir ve şu komutları destekler:

- `--help` — kullanım bilgisi
- `--version` — proje sürümü (`Bi-Tech 0.0.1`)
- `doctor` — `BiTech/knowledge.db` SQLite başlık/boyut ve `models/*.gguf` GGUF başlık/boyut kontrolü

CLI öncelikli çekirdek kararı [ADR-001](adr/001-cli-first.md) belgesindedir.
