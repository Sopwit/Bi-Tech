# ADR-001 — Önce çevrim dışı CLI

Mevcut depoda önce C++20, CMake, Ninja ve CTest ile CLI oluşturuyoruz. Kaynak kodu `apps/cli` altında. SQLite bilgi motoru Aşama 1'de `core` altında geliştirilecek. Mobil istemci daha sonra aynı çekirdeğe C ABI üzerinden bağlanacak. Platform ve model bağımlılıkları ilgili aşamaya kadar eklenmeyecek.
