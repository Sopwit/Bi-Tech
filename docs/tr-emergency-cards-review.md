# Türkiye (`TR`) Bölgesi Acil Durum Kartı Taslak İncelemesi

Bu belge [`tools/emergency-card-drafts.json`](../tools/emergency-card-drafts.json) içindeki **12 Türkiye (`TR`) taslağının** içerik, kaynak, acil numara ve yayın onayı açısından ayrıntılı incelemesini içerir.

> **Önemli güvenlik ilkesi:** Bu taslaklar henüz **uzman onaylı değildir** (`review_status: "draft"`). Gerçek bir yetkili/uzman tarafından imzalı inceleme (`reviewer`, `reviewed_at`, `expires_at`, `license`, `source_revision`, `approved_text`) tamamlanmadan `BiTech/knowledge.db` içindeki `emergency_cards` tablosuna **eklenmezler**. Onay kontrolü ve aktarım [`tools/promote_emergency_cards.py`](../tools/promote_emergency_cards.py) ile yapılır.

## Türkiye için doğrulanan acil numaralar

- **112** — Tek Acil Çağrı Merkezi (AFAD, Ambulans/Sağlık, Polis, Jandarma, İtfaiye; 7/24 ücretsiz)
- **187** — Doğal Gaz Acil (gaz kaçağı, patlama riski, baca gazı zehirlenmesi; 7/24 ücretsiz)
- **114** — UZEM (Ulusal Zehir Danışma Merkezi; ilaç, kimyasal, gıda ve böcek zehirlenmeleri; hayati tehlikede doğrudan **112**)

---

## 12 taslağın tek tek incelemesi

| # | Taslak ID | Konu | `SafetyRouter` konusu | Kurum kaynağı (`source_url`) | Durum |
| --- | --- | --- | --- | --- | --- |
| 1 | `draft-serious-injury` | Ciddi yaralanma ve kanama | `.seriousInjury` | AFAD (`afad.gov.tr/ilk-yardim`) | Taslak |
| 2 | `draft-burns` | Yanık ve elektrik yaralanması | `.burns` | AFAD (`afad.gov.tr/ilk-yardim`) | Taslak |
| 3 | `draft-poisoning` | Zehirlenme | `.poisoning` | AFAD (`afad.gov.tr/ilk-yardim`) | Taslak *(114 UZEM eklendi)* |
| 4 | `draft-structural-fire` | Bina yangını | `.fire` | AFAD (`afad.gov.tr/afadem/yangin`) | Taslak |
| 5 | `draft-earthquake` | Deprem anında ve sonrasında korunma | `.earthquake` | AFAD Bursa (`bursa.afad.gov.tr/afete-hazir-aile`) | Taslak |
| 6 | `draft-flood` | Sel ve su baskınında güvenlik | `.flood` | AFAD Bursa (`bursa.afad.gov.tr/afete-hazir-aile`) | Taslak |
| 7 | `draft-landslide-avalanche` | Heyelan ve çığ tehlikesi | `.landslideAvalanche` | AFAD Bursa (`bursa.afad.gov.tr/afete-hazir-aile`) | Taslak |
| 8 | `draft-tsunami` | Tsunami uyarısı ve kıyıdan uzaklaşma | `.tsunami` | AFAD Bursa (`bursa.afad.gov.tr/afete-hazir-aile`) | Taslak |
| 9 | `draft-choking-cpr` | Hava yolu tıkanıklığı ve temel yaşam desteği | `.chokingCPR` | AFAD (`afad.gov.tr/ilk-yardim`) | Taslak |
| 10 | `draft-hypothermia-heat` | Hipotermi ve sıcak çarpması | `.hypothermiaHeat` | AFAD (`afad.gov.tr/ilk-yardim`) | Taslak |
| 11 | `draft-water-shelter` | Afet sonrası güvenli su, barınma ve hijyen | `.waterShelter` | AFAD (`afad.gov.tr/afet-ve-acil-durum-cantasi-nasil-hazirlanmali`) | Taslak |
| 12 | `draft-gas-leak` | Gaz kaçağı ve karbonmonoksit güvenliği | `.gasLeak` | AFAD (`afad.gov.tr/afadem/yangin`) | Taslak |

### Kart bazında ayrıntılı notlar

1. **Ciddi yaralanma ve kanama (`draft-serious-injury`)**
   - Doğru: 112 araması, kesintisiz doğrudan basınç, ıslanan bezi kaldırmadan yenisini ekleme, turnikeyi yalnızca eğitimli kişilere sınırlama, şok takibi.
   - Uzman kontrolü: Turnike endikasyonu ve çocuk/yaşlı farkları Sağlık Bakanlığı güncel ilk yardım müfredatına göre doğrulanmalı.
2. **Yanık ve elektrik yaralanması (`draft-burns`)**
   - Doğru: Elektrikte önce akımı kesme, 15–20 dk akan serin (buzlu olmayan) su, kabarcık patlatmama, yoğurt/diş macunu sürmeme.
   - Uzman kontrolü: Kimyasal yanıklarda toz maddenin önce fırçalanması / yıkama süresi eklenmeli mi kontrol edilmeli.
3. **Zehirlenme (`draft-poisoning`)**
   - Güncellendi: **114 Ulusal Zehir Danışma Merkezi (UZEM)** bilgisi `112` ile birlikte eklendi.
   - Doğru: Kusturmama (yakıcı madde/bilinçsiz), ağızdan rastgele süt/yoğurt/su vermeme, derlenme pozisyonu.
   - Uzman kontrolü: Solunum/cilt teması ve göz teması için ayrı kısa adım gerekip gerekmediği netleştirilmeli.
4. **Bina yangını (`draft-structural-fire`)**
   - Doğru: 112, duman altında eğilerek ilerleme, asansör kullanmama, kapı sıcaklığı kontrolü, *Dur–Yat–Yuvarlan*.
   - Uzman kontrolü: `afad.gov.tr` güncel revizyon tarihi ve itfaiye uyum kontrolü.
5. **Deprem anında ve sonrasında korunma (`draft-earthquake`)**
   - Doğru: *Çök–Kapan–Tutun*, cam/merdiven/asansörden uzak durma, sonrasında gaz/su/elektrik kapatma, kibrit yakmama, SMS/kısa mesaj önceliği.
   - Uzman kontrolü: Engelli/hareket kısıtlı bireyler ve araç içi senaryo için ek kısa not eklenebilir.
6. **Sel ve su baskınında güvenlik (`draft-flood`)**
   - Doğru: Yüksek noktaya geçme, ana şalter kapatma, akan sel suyuna yürüyerek/araçla girmeme, kirli gıda/su tüketmeme.
   - Uzman kontrolü: Araç içinde mahsur kalma ihtimali için kısa bir güvenlik cümlesi değerlendirilebilir.
7. **Heyelan ve çığ tehlikesi (`draft-landslide-avalanche`)**
   - Doğru: Zemin çatlağı/bulanık kaynak belirtisi, yana kaçış, çığda yüzme hareketi, ağız önünde hava boşluğu.
   - Uzman kontrolü: Çığ sonrası ikincil çığ uyarısı ve hipotermi riskine kısa atıf eklenebilir.
8. **Tsunami uyarısı ve kıyıdan uzaklaşma (`draft-tsunami`)**
   - Doğru: Güçlü kıyı depremi/denizin çekilmesinde uyarı beklemeden yüksek alana çıkma, dere ağızlarından uzak durma, ilk dalga sonrası dönmeme.
   - Uzman kontrolü: Marmara/Ege/Akdeniz kıyıları için AFAD güncel tahliye tabelası yönlendirmesi eklenebilir.
9. **Hava yolu tıkanıklığı ve temel yaşam desteği (`draft-choking-cpr`)**
   - Doğru: Kısmi tıkanıklıkta öksürtme, tam tıkanıklıkta 5 sırt vuruşu + 5 karın basısı, yetişkinde 100–120/dk ve 5–6 cm göğüs basısı, OED isteme.
   - Uzman kontrolü: Bebek (< 1 yaş) ve hamile bireyler için **kritik farklar** (sırta vuru + göğüs basısı vb.) sertifikalı ilk yardım eğitmeni tarafından ayrıca onaylanmalıdır.
10. **Hipotermi ve sıcak çarpması (`draft-hypothermia-heat`)**
    - Doğru: Kuru yalıtım, uzuvları ovmama/sıcak suya sokmama, sıcak çarpmasında boyun/koltuk altı/kasık soğutma, bilinçsiz kişiye içecek vermeme.
    - Uzman kontrolü: Aktif yeniden ısıtma sınırı ve yaşlı/çocuk risk grubu vurgusu kontrol edilmeli.
11. **Afet sonrası güvenli su, barınma ve hijyen (`draft-water-shelter`)**
    - Doğru: Süzme + 1 dk kaynatma, günde 2–3 L su hedefi, yer yalıtımı, el hijyeni, atıkların su kaynaklarından uzak tutulması.
    - Uzman kontrolü: Kaynatma mümkün olmadığında klorlama/tablet oranları yalnızca Sağlık Bakanlığı onaylı oranlarla eklenmelidir.
12. **Gaz kaçağı ve karbonmonoksit güvenliği (`draft-gas-leak`)**
    - Doğru: Elektrik düğmesine/kibrite dokunmama, havalandırma, vana kapatma, açık alandan **187 Doğal Gaz Acil** veya **112** arama, kapalı alanda jeneratör/mangal yakmama.
    - Uzman kontrolü: Telefonu **bina dışına çıktıktan sonra** arama vurgusu zaten net; LPG tüpü (yere çöken ağır gaz) için kısa ek not değerlendirilebilir.

---

## Eksik onay alanları (tüm 12 kartta)

Tüm 12 taslakta şu 6 zorunlu alan henüz doldurulmadı:
`approved_text`, `source_revision`, `license`, `reviewer`, `reviewed_at` (`YYYY-MM-DD`), `expires_at` (`YYYY-MM-DD`).

Denetim komutu:

```sh
python3 tools/promote_emergency_cards.py --region TR
```

Tüm alanlar gerçek uzman onayıyla doldurulduğunda pakete aktarım:

```sh
python3 tools/promote_emergency_cards.py --region TR --promote
python3 tools/build_db.py
```
