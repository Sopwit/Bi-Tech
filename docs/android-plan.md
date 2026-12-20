# Bi-Tech Android Geliştirme Planı

iOS prototipinde (`com.sopwit.BiTech`) doğrulanan tüm mimari, güvenlik ve veri ilkelerini Android tarafına taşımak için hazırlanan geliştirme ve teslim planıdır.

## Süre tahmini

| Aşama | Kapsam | Tahmini süre | Durum |
| --- | --- | --- | --- |
| **0 · Proje iskeleti** | Kotlin + Jetpack Compose + Material 3 (`apps/android/`), API 26–34, Gradle KTS | Yarım gün | ✅ İskelet oluşturuldu |
| **1 · Güvenlik ve veri çekirdeği** | `SafetyRouter`, `KnowledgeStore` (SQLite FTS5), `RAGEngine`, `BiTechModels`, Türkçe kök/eşanlamlı arama | 1 gün | ✅ Yazıldı |
| **2 · Arayüz (iOS paritesi)** | `Ana Sayfa`, `Kütüphane`, `Asistan` (kopyala/paylaş/yeniden oluştur), `Acil Bilgi`, `Ayarlar`, `Lisanslar` | 1–1,5 gün | ✅ Yazıldı |
| **3 · Birim testleri** | `SafetyRouterTest` ve `RAGEngineTest` (karışık niyet, önek negatifleri, hazırlık istisnaları) | Yarım gün | ✅ Yazıldı |
| **4 · `llama.cpp` NDK + JNI** | `CMakeLists.txt`, `llama_bridge.cpp`, `LlamaBridge.kt`, ProGuard, SAF GGUF import | 1,5–2 gün | ✅ Yazıldı (`-PLLAMA_CPP_DIR` ile etkinleşir) |
| **5 · Fiziksel cihaz testi ve ölçüm** | Uçak modu, FTS5 uyumluluğu, 20 sorguluk p95/RAM/pil ölçümü, Dynamic Font / TalkBack | 1–1,5 gün | ⏳ Bekliyor |

**Toplam tahmin:** Tek geliştirici ile **5–7 geliştirici günü** (çekirdek kod ve Compose UI iskeleti tamamlandı; kalan süre NDK `llama.cpp` derlemesi ve gerçek Android cihaz ölçümlerine ayrılır).

---

## iOS → Android modül eşlemesi

| iOS (`BiTech/`) | Android (`apps/android/app/src/main/java/com/sopwit/bitech/`) | Not |
| --- | --- | --- |
| `BiTechApp.swift` | `MainActivity.kt` + `ui/*.kt` | 3 ana sekme (`Ana Sayfa`, `Asistan`, `Acil Bilgi`), `Ayarlar`, `Lisanslar` |
| `SafetyRouter.swift` | `SafetyRouter.kt` | 12 kritik konu, karışık niyet koruması, `exactMatchOnlyTerms`, bölgesel acil numara |
| `KnowledgeStore.swift` | `KnowledgeStore.kt` | `assets/knowledge.db` kopyalama + salt okunur SQLite FTS5, `turkishStem`, `turkishSynonyms`, örtüşme filtresi |
| `RAGEngine.swift` | `RAGEngine.kt` | Sohbet odaklı (`strictGroundedOnly = false`) ve katı kaynak modu |
| `ModelStorage.swift` | `ModelStorage.kt` | `filesDir/models/active.gguf`, 2× boş alan, GGUF magic + SHA-256 doğrulama |
| `InferenceEngine.swift` | `LlamaBridge.kt` + `ClaimVerifier.kt` + `src/main/cpp/llama_bridge.cpp` | Canlı `onPartial` akışı, 2. geçiş `EVET`/`HAYIR` doğrulayıcı ve sayı sözcüğü kontrolü dahil (`-PLLAMA_CPP_DIR` ile tam çıkarım) |
| `StoryReaderView.swift` | `StoriesListScreen` + `StoryReaderScreen` (`ui/BiTechApp.kt`) | `Hikâyeler ve Okuma` rafı (RAG/FTS dışı) |
| `LibraryImageStore` | `LibraryImageStore.kt` | Asenkron `LruCache` görsel yükleme + lisans/yazar atıfı |
| `BiTechTests/` | `src/test/java/com/sopwit/bitech/` | JUnit birim testleri |

---

## Kurulum ve derleme

### Mevcut ortam notları
Bu geliştirme makinesinde şu araçlar hazır:
- OpenJDK 25 (`/opt/homebrew/opt/openjdk@25/bin/java`)
- Android Command-Line Tools (`/opt/homebrew/share/android-commandlinetools`, `platforms/android-34`, `build-tools/34.0.0`)

Yerel derleme için **Android Studio** (önerilen, Gradle Wrapper + NDK kurulumunu otomatik yönetir) veya Gradle 8.x gerekir.

### Bilgi paketini Android `assets/` içine kopyalama

```sh
python3 tools/build_db.py
mkdir -p apps/android/app/src/main/assets
cp BiTech/knowledge.db apps/android/app/src/main/assets/knowledge.db
```

### Android Studio ile açma

1. Android Studio'da **`apps/android/`** klasörünü açın.
2. Gradle senkronizasyonu tamamlandığında bir Android 8.0+ (API 26+) cihaz veya emülatörde çalıştırın.
3. Birim testleri çalıştırmak için: `./gradlew testDebugUnitTest`

---

## Aşama 4–5 için dikkat edilecek teknik notlar

1. **SQLite FTS5 uyumluluğu:** Android'in yerleşik `android.database.sqlite` sürümü üretici/API seviyesine göre FTS5 desteği farklılık gösterebilir. Cihaz testinde FTS5 yoksa `io.requery:sqlite-android` veya NDK ile derlenmiş sabit SQLite 3.x eklenmelidir.
2. **`llama.cpp` NDK derlemesi:** `arm64-v8a` için Android NDK r26+ ile CMake üzerinden `libllama.so` + ince bir JNI köprüsü (`nativeGenerate`, `nativeAbort`) bağlanmalıdır.
3. **Arka plan çalışması:** iOS'taki `UIBackgroundTask` karşılığı olarak Android'de uzun süren çıkarımlar için **WorkManager** veya kısa ömürlü `ForegroundService` (`dataSync`) kullanılmalıdır.
4. **Güvenlik ve lisans:** `SafetyRouter` kuralları, `OpenStax` / `stories` dışlaması ve uzman onayı olmayan `emergency_cards` politikası iOS ile birebir aynıdır.
