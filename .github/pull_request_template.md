## Özet

<!-- Bu PR neyi değiştiriyor ve neden gerekli? -->

## Kontrol listesi

- [ ] `SafetyRouter` kritik / karışık niyetli acil sorguları modelden önce durdurmaya devam ediyor.
- [ ] Bilgi paketi değiştiyse `python3 tools/build_db.py`, `python3 -m unittest tools/test_build_db.py` ve `python3 tools/evaluate_retrieval.py` çalıştırıldı.
- [ ] CLI değiştiyse `cmake --preset debug && cmake --build --preset debug && ctest --preset debug` geçti.
- [ ] iOS değişikliği varsa ilgili Xcode derlemesi ve test hedefi kontrol edildi.
- [ ] İlgili `docs/` veya `README.md` belgeleri güncellendi.
- [ ] Uzman onayı olmayan acil/tıbbi kart `emergency_cards` tablosuna **eklenmedi**.
