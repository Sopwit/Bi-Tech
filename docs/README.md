# Bi-Tech Dokümantasyon Dizini

Bu klasör Bi-Tech iOS prototipinin ve yardımcı CLI aracının mimari, güvenlik, veri hattı, model yönetimi, test ve teslim belgelerini içerir. Proje tanıtımı ve hızlı başlangıç için kök dizindeki [README.md](../README.md) dosyasına bakın.

| Belge | Özet |
| --- | --- |
| [architecture.md](architecture.md) | Modül yapısı, veri akışı şeması ve SQLite şema v2 |
| [safety-and-rag.md](safety-and-rag.md) | `SafetyRouter` kuralları, karışık niyet koruması ve `RAGEngine` modları |
| [knowledge-pipeline.md](knowledge-pipeline.md) | Bilgi paketi üretimi, okuma rafı, görsel manifesti ve determinizm |
| [model-management.md](model-management.md) | `llama.cpp b9180`, `Qwen3 1.7B`, SHA-256 doğrulama ve iptal yönetimi |
| [testing-and-ci.md](testing-and-ci.md) | Python, CMake/CTest, XCTest paketleri ve GitHub Actions CI |
| [iphone-13-setup.md](iphone-13-setup.md) | Fiziksel iPhone 13 imzalama ve GGUF aktarım rehberi |
| [ios-release.md](ios-release.md) | `v0.1.0-ios-prototype` sürüm kaydı ve doğrulanmış kanıtlar |
| [tr-emergency-cards-review.md](tr-emergency-cards-review.md) | Türkiye (`TR`) bölgesi 12 acil durum kartı taslağının detaylı incelemesi |
| [android-plan.md](android-plan.md) | Android geliştirme planı, süre tahmini ve iOS parite tablosu |
| [mobile-prototype-delivery-plan.md](mobile-prototype-delivery-plan.md) | Teslim planı ve kabul kontrol listesi |
| [adr/001-cli-first.md](adr/001-cli-first.md) | Mimari karar kaydı: CLI öncelikli çekirdek |

## İlgili kök belgeler

- [ROADMAP.md](../ROADMAP.md) — Aşama hedefleri ve tarihsel ilerleme günlüğü
- [tools/KNOWLEDGE-SOURCES.md](../tools/KNOWLEDGE-SOURCES.md) — Kaynak lisansları ve editoryal inceleme kuralları
