# Idle Kingdoms — V0.5 Tasarım ve Revizyon Paketi

**Tarih:** 2026-12-08 · **Durum:** R0.1–R0.10 kullanıcı kararları birleştirildi; teknik uygulama planı öneri, kodlama başlamadı.

## Okuma sırası
1. [GAME_DESIGN_V0.5.md](GAME_DESIGN_V0.5.md) — ana tasarım ve oyuncu deneyimi.
2. [DESIGN_DECISIONS.md](DESIGN_DECISIONS.md) — onaylanan kararların izlenebilir kaydı.
3. [MECHANICS_SPECIFICATION.md](MECHANICS_SPECIFICATION.md) — davranış sözleşmeleri, sınır durumları ve açık parametreler.
4. [SYSTEM_DEPENDENCY_MAP.md](SYSTEM_DEPENDENCY_MAP.md) — veri sahipliği, servis sınırları ve yeniden kullanım.
5. [DATA_MIGRATION_PLAN.md](DATA_MIGRATION_PLAN.md) — eski kayıtların korunması, geçiş, kurtarma ve testler.
6. [BALANCE_PLAN.md](BALANCE_PLAN.md) — ekonomi, RNG, savaş ve ücretli/ücretsiz ilerleme.
7. [REVISION_ROADMAP.md](REVISION_ROADMAP.md) — R1–R23 uygulama sırası ve kapılar.
8. [ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md) — sistem bazlı doğrulama sözleşmeleri.
9. [DEFERRED_FEATURES.md](DEFERRED_FEATURES.md) — ertelenmiş/reddedilmiş kapsam ve açık kararlar.

## Ajan için kullanım kuralları
- R0.1–R0.10 kullanıcının açık seçimleri **onaylıdır**. V0.4'ün bunlarla çelişmeyen temel hükümleri devralınır. V0.4 ile çelişen eski notlar tarihsel kayıttır.
- Teknik sözleşmeler ve sayısal örnekler, açıkça onaylı karar olmadığı sürece öneridir. Açık parametreleri kendiliğinden üretim kararı yapma.
- Referans: `WinierKingYT/Kingdom-dle`, `v0.3-mechanics-baseline` → `24797e11cfa9dabbcf574255c829af8c020cd49b`; raporlanan son doküman commit'i `7212bc7`. Bu paket için yeni GitHub doğrulaması yapılmadı.
- İlk işlem yalnızca R1 teknik denetimi ve doküman entegrasyon planı olmalı; kullanıcı onayı olmadan kaynak kodu değiştirme. Mevcut dosyaları (özellikle `SYSTEM_DEPENDENCY_MAP.md`, `DECISIONS.md`, `TEST_BACKLOG.md`) körlemesine üzerine yazma. Geçmişi arşivle, yeni dosyaları uygun şekilde birleştir, diff göster.
- G9.5 ve V0.3 kapsamlı Studio QA ertelendi. Studio Play, manuel UI, mobil ve görsel çalışma kullanıcı onayına kadar yapılmaz. Offline testler, Rojo build, statik analiz, analitik denge, test hazırlığı ve kayıt sözleşmesi denetimi devam edebilir. Çalışma zamanı kanıtı olmayan özellik `RuntimeVerificationPending` olarak işaretlenir.
- Üretim güvenlik bayrakları kapalı kalır. Yeni premium ürün açılmaz. F05 ve Arena sonuçlarının ani çökme kalıcılığı çözülmüş sayılmaz.

## Kaynaklar ve sınırlar
- Kullanıcının `GAME_DESIGN_V0.4.md` (2026-12-08), `REVISION_NOTES.md` (2026-12-07/08) dosyaları; R0.1–R0.10 sohbet kararları; G9.4 ve freeze raporları.
- V0.4 kaynak kodu referansı `6b5cab4` eskidir; burada G9.4 raporu esas alınır. Bu paket canlı Roblox, veri migrasyonu veya güncel kaynak kodu denetimi değildir. Hiçbir repo dosyası düzenlenmedi.
- Resmi Roblox başvuru adresleri (yayın öncesinde güncel kurallar ayrıca doğrulanmalı): https://create.roblox.com/docs/production/monetization/paid-random-items ; https://create.roblox.com/docs/reference/engine/classes/PolicyService ; https://create.roblox.com/docs/reference/engine/classes/MarketplaceService#ProcessReceipt .
