# Idle Kingdoms — G8 Shared World, Territory Conquest & Social PvP (Uygulama Planı)

**Referans Commit:** `6b5cab4`  
**Kaydedilme Tarihi:** 2026-12-08  
**Durum:** Uygulama planı kalıcı olarak repoda saklanmaktadır.

## 1. Çalışma Politikası
- Öncelik mekanikler, sistemler, kabul/regresyon testleri, performans/RNG/DataStore/denge analizleri, Rojo build + statik kontroller, minimum işlevsel UI/Remote bağlantıları ve aşamalı Git commit/push'tır.
- Ertelenenler: Roblox Studio Play, manuel UI, gerçek çok oyunculu Studio testi, mobil uyumluluk, görsel tasarım, nihai model/animasyon/VFX (tümü `docs/TEST_BACKLOG.md`'ye kaydedilir).
- Offline Python analizleri gerçek Luau çalışma zamanı doğrulaması olarak raporlanmaz.
- Tüm üretim güvenlik bayrakları (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_PVP_IN_PROD`, `ALLOW_WORLD_BOSSES_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS`) `false` tutulur.

## 2. Alt Aşamalar (Ayrı Commitler)
1. **G8.0 — Production Safety & Social Foundation:**
   - `ProductionService.stepPlayerJobs` sınırlı düzeltmesi: `EconomyService.AddResources` sonucu doğrulanmadan üretim tamamlanmaz; başarısızlıkta `OutputPending` ile çıktı ve girdi korunur, yeni döngü başlamaz, mükerrer teslim engellenir, kayıt/yeniden yükleme ve `CivilizationRunId`/`civGen` izolasyonu sağlanır.
   - `SocialService`: Aktif oyuncu listesi, 10 ayrı karşılaştırma kategorisi (keyfi `PowerScore` yok; açık ve kilitli/devre dışı filtrelenmiş koleksiyon oranı), 30 sn süreli, spam korumalı, `CivilizationRunId` bağlı, mükerrer kabul engelli düello davet sistemi.
2. **G8.1 — Territory Conquest:**
   - 4 stratejik karakol (`ForestOutpost` +%10 odun, `MiningOutpost` +%10 taş+demir cevheri, `TradeOutpost` +%10 pasif Gold, `MilitaryOutpost` +%10 açık dünya NPC asker hasarı — tümü provisional).
   - `TerritoryService` (`Neutral/Guarded/Capturing/Controlled/Contested`), 18 stud yarıçap, 20 sn fetih, min 2 yaşayan asker, oyuncu başı maks 2 bölge, en az 1 atanmış muhafız + 30 sn terk edilme, kamp muhafızlığı ile karşılıklı dışlama, `ModifierService` + `PassiveIncomeService.FlushNow` + `CombatService.RefreshSoldierStats` entegrasyonu, Merge/NewWorld/SessionLost/ayrılma temizliği, Dungeon/PvP izolasyonu, ortak kaynak erişiminin korunması.
3. **G8.2 — Consensual Army Duels:**
   - `ALLOW_PVP_IN_PROD = false`, açık dünyada PvP kapalı, karşılıklı onaylı izole arena düellosu (`DuelService`).
   - 1–8 gerçek yaşayan asker doğrulaması ve geçici savaş kopyası snapshot'ı (bölge bonusu hariç; kalıcı koleksiyon + aktif Kral + medeniyet yetenekleri dahil), gerçek asker/ekonomi/kaynak kaybı yok, 180 sn süre sınırı, kazanan/HP oranı/beraberlik/teslim/iptal, ekonomik PvP ödülü yok, kalıcı `duelStats` (`wins/losses/draws`), Encounter/Merge/NewWorld çakışma engeli.
4. **G8.3 — Shared World Boss:**
   - `ALLOW_WORLD_BOSSES_IN_PROD = false`, `StoneGolem` (`2500 HP`, `18` normal hasar, `2.5 sn`, `600 sn` respawn, `8 stud` / `25` hasar / `1.5 sn` ön uyarılı alan saldırısı), sabit savunma kuleleri hariç PvE savaş.
   - `BossSpawnGeneration` bazlı overkill'siz katkı defteri (`EffectiveDamage`, `ActiveKingDamage`), min `%5` katkı eşiği, oransal ödül havuzu (`300W/200S/150F/100G/30Shard/200XP` yuvarlamada havuzu aşmadan), yalnızca aktif Kral hasarından XP, son vuruş normal mob ödülü yok, oyuncu bazlı `rewardId` + G6.4 uyumlu geri alma ve `SavePlayer`/`VerifyAuthoritativeRecord` doğrulaması.
