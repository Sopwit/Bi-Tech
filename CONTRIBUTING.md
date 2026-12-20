# Katkıda Bulunma

Bi-Tech'e katkı sağladığınız için teşekkürler. Tüm değişikliklerin çevrim dışı çalışma, güvenlik önceliği ve lisans şeffaflığı ilkelerine uyması gerekir.

## Geliştirme ortamı

```sh
python3 tools/install_llama.py
python3 tools/build_db.py
python3 -m unittest tools/test_build_db.py
python3 tools/evaluate_retrieval.py
```

CLI için:

```sh
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

## Güvenlik ve içerik kuralları

- Aktif afet, tıbbi acil durum ve belirsiz yüksek riskli sorgular `SafetyRouter` tarafından model çağrılmadan durdurulmalıdır.
- Uzman onayı (`reviewer`, `reviewed_at`, `expires_at`, `license`, `source_revision`, `approved_text`) olmayan acil durum kartları `tools/emergency-cards-approved.json` dosyasına eklenmemelidir. Taslaklar `tools/emergency-card-drafts.json` içinde tutulur ve `python3 tools/promote_emergency_cards.py --region TR` ile denetlenir.
- OpenStax (`CC BY-NC-SA 4.0`) ve `stories` (`Hikâyeler ve Okuma`) kayıtları model bağlamına gönderilmemelidir.
- Görsel eklemelerinde Wikimedia Commons yazar/lisans/dosya sayfası atıfları `tools/enrich_image_manifest.py` ile güncellenmelidir.

## Pull Request

Lütfen `.github/pull_request_template.md` kontrol listesini doldurun ve büyük değişiklikleri anlamlı commitlere bölün.
