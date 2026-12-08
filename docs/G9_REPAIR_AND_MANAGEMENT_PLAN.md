# Idle Kingdoms — G9.2 Technical Repairs & G9.3 Management Mechanics Planı

**Referans Commit:** `a8ab840`  
**Kaydedilme Tarihi:** 2026-12-08  
**Durum:** G9.2 teknik onarımları ve G9.3 yönetim mekanikleri için kalıcı uygulama planı.

## 1. Çalışma Politikası
- Mekanik geliştirme, teknik onarım, kabul/regresyon testleri, statik & offline analiz, minimum işlevsel UI/Remote, Rojo build, aşamalı commit ve GitHub push yapılır.
- Roblox Studio Play, manuel UI, mobil, görsel tasarım, animasyon/VFX ve kapsamlı ekonomi dengesi revizyonu kapsam dışıdır.
- Tüm 7 üretim güvenlik bayrağı `false` tutulur. Studio bağımlı testler `docs/TEST_BACKLOG.md` dosyasına kaydedilir.

## 2. Commit Planı (7 Ayrı Commit)
1. **G9.2-A (`F01`, `F05`, `F09`):** Benzersiz `BossSpawnId` tabanlı `WorldBoss:<BossSpawnId>:<UserId>` ödül kimliği; `recentDuelIds` ile düello sonuç dedup'unun `recentRewardIds` ekonomik ödül halkasından ayrılması; ödül kaydı sırasında `Merge`/`NewWorld` blokajı, `OnSaveSucceeded` pending uzlaştırması ve stale-snapshot güvenliği.
2. **G9.2-B (`F02`, `F07`, `F03`):** `WorldBossService`'teki ayrı `soldierAttackTimers` kaldırılarak `CombatService` ortak asker saldırı/cooldown döngüsüne bağlanması (`Stop`/`HoldPosition`/kamp-bölge muhafızı korunumu, normal mob ganimeti yok, temizlik); `GetAssignedTerritoryGuardCount` fiziksel mesafe, güvenli köy dışı, oturum ve medeniyet doğrulaması.
3. **G9.2-C (`F06`, `F08`):** 7/7 üretim güvenlik bayrağının tüm girişlerde (`SendDuelInvite` ön-kapısı, kapalı `StoneGolem` model/döngü/UI engeli, Studio yardımcıları `IsStudio()`) kapatılması; `SessionLost` ve `Unknown` durumlarında 10 servisin tamamının oyuncu-bazlı dondurulması/temizlenmesi.
4. **G9.2-D (`F04`, `F11`, `F12`):** `ProductionService` sınırlı teslimat geçmişi (64 FIFO + bina bazlı `lastDeliveredJobId`/`jobSeq`); medeniyet geçişinde `TradeService.CleanupPlayer`; `EquipItem`, `KingMoveInput` ve tüm Remote'larda tip/`NaN`/`Inf`/rate-limit/bağlam sıkılaştırması.
5. **G9.3-A — Bina Yıkma:** `BuildingService.TryDemolishBuilding` (Ev, Kışla, Ahır, Okçu Merkezi, Büyücü Akademisi, Market, Demir Eritme, Kamplar, Kuleler; Ana Kale yasak, 0 iade, açık onay + `requestId` + `expectedSourceCivId`, nüfus/ordu/aktif üretim/`OutputPending` koruması, kamp işçi/muhafız temizliği, `FlushNow`, navigasyon temizliği, kalıcı varyant koruması).
6. **G9.3-B — Bina Taşıma:** `BuildingService.TryMoveBuilding` (kişisel köy içi normal binalar; kimlik/varyant/seviye/sahiplik koruma, 0 maliyet/iade, atomik footprint geçişi, aktif üretim engeli, plot & yol koruması).
7. **G9.3-C — NPC Terhis, Kabul Testleri & Dokümantasyon:** `UnitService.DismissWorker` (0 iade, bekleyen yük reddi, son işçi güvenlik kısıtı, görev/kamp/navigasyon/nüfus temizliği, koleksiyon koruması) + `CombatService.DismissSoldier` (0 ödül/iade, aktif savaş reddi, muhafız/boss/timer/rota temizliği, koleksiyon & düello izolasyonu) + `RunG9VerifySuite` + offline analiz + 10 doküman güncellemesi.

## 3. Kapsam Dışı
RNG Arena, sur/kapı, köy baskını, köy konumu seçimi, ortak dünya snapshot'ı, Merge 4 / Çağ 4, büyük denge değişikliği, nihai UI/mobil/model/animasyon/VFX, Studio Play.
