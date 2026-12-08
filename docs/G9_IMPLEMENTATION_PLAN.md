# Idle Kingdoms — G9.0 & G9.1 Tam Mekanik Envanteri ve Eksik Sistem Analizi Planı

**Referans Commit:** `cdf2513`  
**Kaydedilme Tarihi:** 2026-12-08  
**Kapsam:** Yalnızca kaynak kodu incelemesi, mekanik envanteri, bağımlılık haritası, eksik sistem analizi, teknik bulgular, denge listesi ve QA kapsam matrisi.

## 1. Çalışma Politikası
- Roblox Studio Play, manuel UI, mobil test, model/animasyon/VFX, mekanik değişikliği, yeni servis geliştirme, üretim bayraklarını açma ve test silme **yasaktır**.
- Yalnızca kaynak kodu incelemesi, statik analiz, sınırlı offline hesaplamalar ve repo içi dokümantasyon üretimi yapılır.
- Tüm bulgular gerçek kaynak kodundaki dosya, fonksiyon ve satır aralıklarıyla doğrulanır; uygulama durumu ile doğrulama durumu kesin olarak ayrılır (`Rojo build` tek başına mekanik doğrulaması değildir).

## 2. Çıktı Belgeleri
1. `docs/G9_IMPLEMENTATION_PLAN.md` — Bu görev talimatı ve kapsam kaydı.
2. `docs/MECHANICS_INVENTORY.md` — En az 34 kategoriyi kapsayan, benzersiz `MechanicId` ve 15 şablon alanıyla tam mekanik envanteri.
3. `docs/SYSTEM_DEPENDENCY_MAP.md` — Gerçek `require` bağımlılıkları, `Bootstrap` başlangıç sırası, callback/provider bağlantıları, döngüler, yaşam döngüsü ve Remote erişim haritası.
4. `docs/MECHANICS_GAP_ANALYSIS.md` — Başlangıç tasarım belgeleri (`V0.1`/`V0.2`/`V0.3`) vs güncel kod karşılaştırması (`RNG Arena`, `Surlar & Kapılar`, `Köy Yönetimi`, `Idle Oynanış`, `Oyuncu İlerlemesi`, `Dünya Devamlılığı`) ve karar matrisi.
5. `docs/TECHNICAL_FINDINGS.md` — `F01–F06` özel incelemeleri + denetimde saptanan ek kanıtlı bulgular (`P0/P1/P2/P3`, kanıtlanmış kusurlar vs potansiyel riskler ayrı).
6. `docs/BALANCE_BACKLOG.md` — Mevcut değerleri değiştirmeden 16 başlıkta denge envanteri (offline vs canlı çalışma zamanı ayrımıyla).
7. `docs/QA_COVERAGE_MATRIX.md` — `StudioTestSuite.luau` ve `TEST_BACKLOG.md` bazlı mekanik-test matrisi (`M3`, `G6`, `G7`, `G8` canlı doğrulama eksiği açıkça işaretli).
8. `docs/PROJECT_STATUS.md` ve `next.md` kısa G9.0/G9.1 güncellemesi (`TEST_BACKLOG.md` kayıtları korunur).

## 3. Durma Koşulu
- Yalnızca dokümantasyon commit'i oluşturup `origin/main` dalına push et; oyun kaynak kodunda değişiklik yapma; G9.2, G9.3 veya QA aşamasına kendiliğinden başlama ve kullanıcı incelemesi için dur.
