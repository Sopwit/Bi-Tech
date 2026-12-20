# Güvenlik Politikası

Bi-Tech bir çevrim dışı bilgi ve acil durum başvuru prototipidir. Hem yazılım güvenliği açıklarını hem de kullanıcı güvenliğini etkileyebilecek yanlış/yanıltıcı acil durum içeriklerini ciddiyetle ele alırız.

## Kapsam

- Kritik veya karışık niyetli bir acil sorgunun `SafetyRouter` tarafından atlanıp yerel modele düşmesi
- Doğrulanmamış model metninin `strictGroundedOnly` (katı kaynak) modunda gösterilmesi
- SQLite/GGUF doğrulama veya SHA-256 kontrolünün atlanabilmesi
- Acil durum rehberlerinde tehlikeli veya güncel olmayan bilgi

## Bildirim

Lütfen halka açık issue açmadan önce depo sahibine GitHub üzerinden doğrudan veya **GitHub Security Advisories** (Private vulnerability reporting) üzerinden ulaşın. Bildirimde mümkünse şu bilgileri ekleyin:

- Etkilenen sürüm / commit
- Sorgu veya yeniden üretme adımları
- Beklenen ve gözlenen davranış

*(Not: Acil bir durumla karşı karşıyaysanız lütfen doğrudan yerel acil yardım numarasını — Türkiye'de **112** — arayın.)*
