# Idle Kingdoms V0.5 — R1 Teknik Kod Denetimi (`R1_CODE_AUDIT.md`)

**Tarih:** 2026-12-09 · **Aşama:** R1 — Salt Okunur Teknik Denetim  
**Baseline Doğrulaması:**
- **V0.3 Mekanik Baseline Commit:** `24797e11cfa9dabbcf574255c829af8c020cd49b` (`24797e1`) — `origin/main` üzerinde doğrulandı.
- **Git Tag:** `v0.3-mechanics-baseline` → `24797e11cfa9dabbcf574255c829af8c020cd49b` (`refs/tags/v0.3-mechanics-baseline^{}` uzak depoda doğrulandı).
- **Freeze Commit (`HEAD` & `origin/main`):** `7212bc7` (`docs(freeze): record V0.3 checkpoint and development freeze status`).
- **Çalışma Dizini:** Denetim başlangıcında tamamen temiz (`git status --short` boş). `src/` altında hiçbir oyun kaynak kodu değiştirilmedi.
- **Üretim Güvenlik Bayrakları (`Config.luau:L365–376, L740`):** **9/9 bayrak `false`** (`ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS`, `ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_PVP_IN_PROD`, `ALLOW_RNG_ARENA_IN_PROD`, `ALLOW_WORLD_BOSSES_IN_PROD`, `ALLOW_DEPLETABLE`).
- **Doğrulama Politikası:** Bu belge yalnızca statik kod incelemesi ve belge analizine dayanır. Roblox Studio Play çalıştırılmadı; mevcut M3–G9.4 canlı testleri **`RuntimeVerificationPending`** durumundadır ve **`F05` / Arena ani çökme kalıcılığı çözülmemiştir**.

---

## 1. Gerçek Kaynak Kodu Envanteri (`src/` — 36 Dosya, 39.632 Satır)

Rojo eşlemesi ([default.project.json](../default.project.json)): `ReplicatedStorage/Shared`, `ServerScriptService`, `StarterPlayer/StarterPlayerScripts`.

### 1.1 Paylaşılan Modüller (`src/ReplicatedStorage/Shared/` — 6 Dosya, 3.383 Satır)
| Dosya | Satır | Mevcut Sorumluluk | V0.5 Etki Seviyesi |
|---|---:|---|---|
| [ContentCatalog.luau](../src/ReplicatedStorage/Shared/ContentCatalog.luau) | 1.656 | 7 nadirlik (`Secret` dahil), `KEEP_VARIANTS`(3), `EQUIPMENT`(6), `KINGS`(6), `WORKER_VARIANTS`(5), `SOLDIER_VARIANTS`(20), `BUILDING_VARIANTS`(21), `TABLES`(13 banner), `IsContentEligible`, `ComputeArenaCost` | **Yüksek** (6 nadirlik, 4 çağ, Keep→Irk, 2 çark) |
| [Config.luau](../src/ReplicatedStorage/Shared/Config.luau) | 1.339 | `GRID_SIZE=12`, 4 `PLOT_ORIGINS`, `RESOURCES`(6), `AGES`(1..3), `MERGE_TIERS`(1..3), `BUILDINGS`, `SOLDIER_TYPES`, `SKILLS`(13), `DUEL`, `WORLD_BOSSES`, `TERRITORIES`, `PROTOTYPE_ACCESS`/`WORLD_SESSION` bayrakları | **Çok Yüksek** (Age/IronOre kaldır, Kale tavanı, 8 oyuncu, depo cap) |
| [EncounterCatalog.luau](../src/ReplicatedStorage/Shared/EncounterCatalog.luau) | 237 | 4 izole arena slotu, `BOSS_ABILITIES`, `BanditHideout`(3 aşama) ve `BattleTower`(5 kat) | **Yüksek** (tek 10 katlı Dungeon merdivenine dönüşüm) |
| [GridMath.luau](../src/ReplicatedStorage/Shared/GridMath.luau) | 51 | Sabit `12×12` plot grid ↔ dünya koordinat dönüşümü | **Yüksek** (`12→20` dinamik köy boyutu + yerel merkez) |
| [RecipeCatalog.luau](../src/ReplicatedStorage/Shared/RecipeCatalog.luau) | 50 | Yalnızca `SmeltIron` (`3 IronOre + 2 Wood → 1 Iron`, `10 sn`) | **Emekli / Dönüşüm** (`IronOre` kaldırılır) |
| [UnitCommands.luau](../src/ReplicatedStorage/Shared/UnitCommands.luau) | 50 | 7 birim komutu (`Move/Gather/Attack/Stop/Return/HoldPosition/ResumeAuto`) | **Orta** (`Capture`/`Defend` + formasyon/grup uzantısı) |

### 1.2 Sunucu Katmanı (`src/ServerScriptService/` — 24 Dosya, 29.848 Satır)
| Dosya | Satır | Not / Modülerlik Gözlemi |
|---|---:|---|
| [StudioTestSuite.luau](../src/ServerScriptService/Services/StudioTestSuite.luau) | 7.372 | Studio-only (`IsStudio()`); `33` test eylemi (`RunP21..RunG94VerifySuite`). R2 sonrası domain test dosyalarına bölünmeye uygun. |
| [CombatService.luau](../src/ServerScriptService/Services/CombatService.luau) | 3.260 | **R2 Birincil Bölme Adayı.** `stepCombat` tek başına `950` satır (`L1062–2011`); asker, kamp/bölge muhafızı, mob/raider, EnemyCamp, kule, WorldBoss ve RTS komutlarını tek dosyada tutar. |
| [Bootstrap.server.luau](../src/ServerScriptService/Bootstrap.server.luau) | 2.312 | **R2 Birincil Bölme Adayı.** `L1552–2312` (`761` satır = %33) hâlâ eski inline Studio testlerini (`RunP11..RunPerf20Workers`) barındırır; `L760–1544` (`785` satır) 61 inline Remote işleyicisidir. |
| [BuildingService.luau](../src/ServerScriptService/Services/BuildingService.luau) | 1.992 | Köy binaları, dış kamplar, savunma kuleleri, 3D placeholder model üreticileri, yıkım/taşıma ve `CheckUnlockAccess`. R6/R7'de inşaat kuyruğu ve sur eklenmeden önce model fabrikası + job ayrımı önerilir. |
| [PlayerStateService.luau](../src/ServerScriptService/Services/PlayerStateService.luau) | 1.903 | **R2/R3 Kritik.** Schema v1–v7 migrasyon, `LoadPlayer`, `SavePlayer`, `CommitCivilizationTransition`, offline kazanç, XP, Duel/Arena stats ve `Age` atlama (`L1769–1901`). Yeni P0/P1 hata tespit edildi (`R1-F01`). |
| [EncounterService.luau](../src/ServerScriptService/Services/EncounterService.luau) | 1.597 | Solo `BanditHideout`/`BattleTower`, `F05` `pendingPersistRewardIds`/`settlementInProgress` ve boss yetenekleri. |
| [DuelService.luau](../src/ServerScriptService/Services/DuelService.luau) | 1.358 | `ArmyDuel` + `CollectionArena` (`G9.4`), `0.10 sn` döngü, ayrı saldırı/LoS/AoE çözümü. |
| [UnitService.luau](../src/ServerScriptService/Services/UnitService.luau) | 1.328 | İşçi simülasyonu, `task.delay` eğitim kuyruğu (`L1058`), kamp ataması ve terhis. |
| [WorldBossService.luau](../src/ServerScriptService/Services/WorldBossService.luau) | 1.142 | `StoneGolem`, overkill'siz katkı, `GolemQuake`, `F05` pending ödül kaydı. |
| [KingService.luau](../src/ServerScriptService/Services/KingService.luau) | 1.013 | 2.5D Kral hareketi, 5 yetenek, `CombatContext`, güvenli köy iyileşmesi. |
| [TerritoryService.luau](../src/ServerScriptService/Services/TerritoryService.luau) | 774 | 4 sabit karakol, 20 sn fetih, 30 sn terk edilme, çalışma zamanı sahipliği. |
| [RNGService.luau](../src/ServerScriptService/Services/RNGService.luau) | 726 | `RollTable`, `UnlockWithShards`, boolean `collection`, RAM-only 64'lük dedup. |
| [ProductionService.luau](../src/ServerScriptService/Services/ProductionService.luau) | 664 | `IronSmelter` `0.5 sn` döngü, `OutputPending`, `MAX_DELIVERED_JOB_IDS=64`. |
| [ResourceService.luau](../src/ServerScriptService/Services/ResourceService.luau) | 616 | Plot + 3 sabit ortak bölge düğümü, `15 sn` respawn, `IronVein` Age kapısı. |
| [SocialService.luau](../src/ServerScriptService/Services/SocialService.luau) | 616 | 10 kategori karşılaştırma, 30 sn düello daveti, `gameMode` sabitleme. |
| [PlotService.luau](../src/ServerScriptService/Services/PlotService.luau) | 610 | 4 sabit `12×12` plot, placeholder Kale (`L41–82`), `ApplyKeepAgeVisual` (`L550–576`). |
| [ModifierService.luau](../src/ServerScriptService/Services/ModifierService.luau) | 559 | Merkezi stat/maliyet hesaplayıcı; `normalizedArena` seçeneği; bağlam allowlist/buff tavanı henüz yok. |
| [WorldSessionService.luau](../src/ServerScriptService/Services/WorldSessionService.luau) | 524 | Atomik `NewWorld`/`Merge` tam sıfırlama hattı, `StudioLocalAdapter` + `ReservedServerIdAdapter`. |
| [MergeService.luau](../src/ServerScriptService/Services/MergeService.luau) | 317 | `MERGE_TIERS[1..3]` değerlendirme (Altın yalnız eşik, kesinti yok; Age kontrolü `L88–91`). |
| [NavigationService.luau](../src/ServerScriptService/Services/NavigationService.luau) | 314 | `[-180, +180]` tek küresel A\* grid (`CELL=6`), `avoidSafePlots`, `navVersion`. |
| [SkillService.luau](../src/ServerScriptService/Services/SkillService.luau) | 273 | 13 skill düğümü, Merge'de sıfırlanan medeniyet skilleri, Age/Merge kontrolü. |
| [EconomyService.luau](../src/ServerScriptService/Services/EconomyService.luau) | 228 | 6 kaynak cüzdanı (sınırsız — depo cap yok, `pendingRewards` yok). |
| [TradeService.luau](../src/ServerScriptService/Services/TradeService.luau) | 179 | Sabit 10'lu paket NPC alım/satım (saatlik RNG fiyat yok, Çağ 3 Demir kapısı var). |
| [PassiveIncomeService.luau](../src/ServerScriptService/Services/PassiveIncomeService.luau) | 171 | `1.0 sn` kesirli pasif Altın (`House Lv.1–3`), `FlushNow`. |

### 1.3 İstemci Katmanı (`src/StarterPlayer/StarterPlayerScripts/` — 6 Dosya, 6.401 Satır)
| Dosya | Satır | Gözlem |
|---|---:|---|
| [HUDController.client.luau](../src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau) | 3.548 | **R2 Birincil Bölme Adayı.** 13 ayrı panel/modal tek dosyada (`EquipmentPanel`, `EncounterPanel`, `TradeProdPanel`, `RNGPanel`, `CompetitionPanel`, `BuildPanel`, `CampPanel`, `TowerPanel`, `WorkerPanel`, `ArmyPanel`, `MergePanel`, `WorldPanel` + `TopBar`). |
| [InputController.client.luau](../src/StarterPlayer/StarterPlayerScripts/InputController.client.luau) | 989 | Basit + RTS kutu seçimi, bina/kamp/kule yerleştirme önizlemesi, Kral `WASD/E/F`. |
| [SharedWorldUI.luau](../src/StarterPlayer/StarterPlayerScripts/SharedWorldUI.luau) | 749 | Sosyal, Bölge, Düello, `CollectionArena` takım kurucu, Dünya Bossu paneli. |
| [CollectionUI.luau](../src/StarterPlayer/StarterPlayerScripts/CollectionUI.luau) | 663 | 6 sekmeli koleksiyon & banner arayüzü. |
| [CameraController.client.luau](../src/StarterPlayer/StarterPlayerScripts/CameraController.client.luau) | 253 | İzometrik `Scriptable` kamera, Kral takip ve Arena odağı. |
| [SkillTreeUI.luau](../src/StarterPlayer/StarterPlayerScripts/SkillTreeUI.luau) | 199 | Veri odaklı Skill Tree penceresi. |

---

## 2. Yeni ve Kritik Kod Denetimi Bulguları

### 2.1 `R1-F01` (YENİ — P0/P1 Veri Kaybı Kusuru): `CommitCivilizationTransition` Bellek İçi `duelStats` / `arenaStats` / `recentDuelIds` Düşürmesi
- **Kanıt:** [PlayerStateService.luau:L1648–1657](../src/ServerScriptService/Services/PlayerStateService.luau#L1648-L1657)
- **Mevcut Kod Davranışı:** `CommitCivilizationTransition` içinde `profPayload` (`L1527`, `buildPersistentProfilePayload` `L1272–1300`) DataStore'a `recentDuelIds`, `duelStats` ve `arenaStats` alanlarını doğru yazar. Ancak commit başarılı olduktan sonra bellek içi `persistentProfiles[userId]` yeniden kurulurken (`L1648–1657`) yalnızca `mergeCount`, `playerLevel`, `playerXP`, `highestTowerFloor`, `encounterFirstClears`, `recentRewardIds`, `encounterCooldowns`, `permanentUnlocks` kopyalanır; **`recentDuelIds`, `duelStats` ve `arenaStats` tamamen atlanır**.
- **Etki:** Başarılı bir Merge veya NewWorld geçişinin hemen ardından oyuncunun bellek içi `duelStats`, `arenaStats` ve `recentDuelIds` alanları `nil` olur (`0` / boş okunur). Bir sonraki `SavePlayer` (120 sn autosave veya çıkış kaydı) DataStore'daki kalıcı istatistikleri `0` ile ezer. (`LoadPlayer:L1141–1144` ve `SyncFromAuthoritativeRecord:L1714–1717` bu alanları koruduğu için yalnızca canlı `Committed` geçiş sonrasında tetiklenir.)
- **Hedef Aşama:** **R3.0** (ilk kalıcılık düzeltme dilimi) — R1'de kod değiştirilmedi.

### 2.2 `R1-F02` (`F05` + Arena Ani Çökme Kalıcılığı + Satın Alma Makbuz Boşluğu — ÇÖZÜLMEDİ)
- **Encounter & WorldBoss (`F05`):**
  - [EncounterService.luau:L96–97, L155–216, L1120–1121](../src/ServerScriptService/Services/EncounterService.luau#L155-L216) ve [WorldBossService.luau:L70–71, L413–498, L1068–1069](../src/ServerScriptService/Services/WorldBossService.luau#L413-L498) G9.2-A'da `settlementInProgress`, `pendingPersistRewardIds`, `CheckTransitionBlock` ve `ReconcilePendingRewards` korumasını kazanmıştır.
  - **Kalan Gerçek Boşluklar:**
    1. Ödül önce RAM'de uygulanır (`EconomyService.AddResources`, `RNGService.ApplyPreRolledLoot`, `PlayerStateService.AddPlayerXP`), ardından `SavePlayer(player, false)` çağrılır. `UpdateAsync` dönmeden ani sunucu çökmesinde RAM ile DataStore kopar.
    2. `pendingPersistRewardIds` yalnızca RAM'de yaşar; oyuncu ayrıldığında (`CleanupPlayer:L1120` / `L1068`) veya sunucu çöktüğünde silinir.
    3. `PlayerStateService.recentRewardIds` 32 elemanlı FIFO halkadır (`L76`); uzun vadeli satın alma (`ProcessReceipt`) tekilleştirmesi için yetersizdir.
- **Arena & Düello İstatistikleri:**
  - [DuelService.luau:L475–477](../src/ServerScriptService/Services/DuelService.luau#L475-L477) yalnızca `PlayerStateService.RecordArenaResult` / `RecordDuelResult` çağırır; `SavePlayer` çağırmaz. Anlık sunucu çökmesinde son `<=120 sn` içindeki Arena maç sonucu kaybolabilir.
- **RNG Dedup:** [RNGService.luau:L26, L133–147](../src/ServerScriptService/Services/RNGService.luau#L133-L147) `MAX_DEDUP_IDS = 64` yalnızca bellek içidir; DataStore'a yazılmaz.
- **Sonuç:** `F05` ve Arena ani çökme kalıcılığı **çözülmemiştir**; V0.5 kuralına uygun olarak R3 dayanıklı mutasyon/ödül defteri ve R20 doğrulaması tamamlanmadan hiçbir üretim bayrağı veya premium ürün açılmaz.

### 2.3 `R1-F03` (`F10` — Açık P3 Tutarsızlık)
- [PlayerStateService.luau:L287–297](../src/ServerScriptService/Services/PlayerStateService.luau#L287-L297) `ensureProfileDefaults` hâlâ `StandardArcher`, `StandardMage`, `StandardArcherTower`, `StandardMageTower` anahtarlarını eklemez (`defaultRNGData():L231–246` ekler). **R3.0** içinde tek katalog kaynağına bağlanacaktır.

### 2.4 `R1-F04` (`Bootstrap.server.luau` İçinde 761 Satır Inline Eski Test Kodu)
- [Bootstrap.server.luau:L1552–2312](../src/ServerScriptService/Bootstrap.server.luau#L1552-L2312) arasında `9` eski Studio test eylemi (`AddResources`, `TestOfflineMath`, `SimulateTwoPlayerT11AndCleanup`, `RunP11VerifyCore`, `RunP11VerifyPendingCamp`, `RunP11VerifyPersistenceAndLocks`, `RunP2VerifySuite`, `RunP2Real60sMeasure`, `RunPerf20Workers`) ve bir test `Heartbeat` bağlantısı (`L2286`) doğrudan `Bootstrap.server.luau` içindedir. **R2.0**'da davranış değiştirmeden `StudioTestSuite` altına taşınmalıdır.

### 2.5 `R1-F05` (G9.4 `CollectionArena` Bütçe / Denge & V0.5 4-Çağ Uyumsuzluğu)
- [ContentCatalog.luau:L1630–1656](../src/ReplicatedStorage/Shared/ContentCatalog.luau#L1630-L1656) `ComputeArenaCost` yalnızca `baseClassPoints * rarityMult` (veya `arenaCostOverride`) hesaplar; V0.5 koleksiyon çağı (`stage 1..4`) henüz yoktur. `BALANCE_BACKLOG.md` Bölüm 8'deki Süvari/Legendary/Okçu dengesizliği V0.5 karşı-sınıf (`+%25`) ve 4-çağ kurallarıyla **R19**'da yeniden simüle edilmelidir.

---

## 3. V0.5 Kritik Tasarım Alanlarının Mevcut Kod Üzerindeki Etkisi

### 3.1 Kalıcı Köy & Kısmi Merge (`R01-01..09`, `R10-01/02/09/11`, `M02`)
Mevcut kodda Merge (`MergeService.luau` → `WorldSessionService.luau`) **tam medeniyet sıfırlaması** yapar ve V0.5 ile temel 6 noktada çelişir:
1. **Bina & Yerleşim Sıfırlaması:** `WorldSessionService.buildFreshCivilizationPayload` (`L164–200`) `buildings` listesini tek `StandardHouse`'a indirir; `resetLocalGameplayToNewCivilization` (`L248–252`) plot'u `ReleasePlot → AssignPlot` ile tamamen temizler. **V0.5:** Kale, tüm ana köy binaları/seviyeleri/yerel koordinatları, genişleme ve sur **korunur**.
2. **Skill Tree Sıfırlaması:** `WorldSessionService.luau:L191, L242, L255` `civilizationSkills = {}` sıfırlar. **V0.5 (`R01-06`):** Skill Tree **korunur**.
3. **Altın Ücreti Eksikliği:** `MergeService.luau:L182–186` `minGold`'u yalnız eşik olarak kontrol eder (`not separately deducted`); V0.5'te (`R01-02`) Merge için Altın ücreti **alınır**, ardından `Wood/Stone/Food/Gold/Iron` sıfırlanır (mevcut kod `STARTING_RESOURCES` = `60W/20S/40F` verir; V0.5 sıfır kaynak + 2 işçi ile başlar).
4. **Dış Dünya Sahipliği Sıfırlaması:** `WorldSessionService.luau:L189–190, L236–238` `camps = {}`, `defenses = {}` yapar ve `TerritoryService.OnPlayerCivilizationChanged` ile tüm fethedilmiş bölgeleri bırakır. **V0.5 (`R01-05`):** Aynı dünyadaki topraklar, dış kamplar, dış kuleler, ileri kışlalar ve Kadim Hisar sahipliği **korunur**; ek olarak **10 dk NPC saldırı koruması + yeni fetih kısıtı** eklenir.
5. **Görev Şablonları & Kuyruk Ayrımı:** `UnitService.luau:L674–718` atamaları tekil işçi kayıtlarında tutar; `RecruitWorker:L1058` geçici `task.delay` kullanır; inşaat kuyruğu hiç yoktur. **V0.5 (`R01-04`, `R10-01/02`):** Kalıcı `assignmentTemplates` ve aktif `constructionJobs` korunur; `trainingJobs` iptal edilir; yeni 2 işçi boş kayıtlı görev şablonlarına otomatik atanır.
6. **Kale Seviyesi Eksikliği:** `PlotService.luau:L41–82` ve `Config.BUILDINGS.Keep` içinde `keepLevel` kavramı yoktur (`Keep` sadece `2×2` görsel/depo merkezidir). **V0.5 (`R01-08`):** `keepLevel` kalıcı köyün ana ilerleme göstergesidir; Merge `keepLevel` tavanını artırır, mevcut Kale seviyesini korur.

### 3.2 Medeniyet `Age` Sisteminin Kaldırılması (`R01-10`, `M01`)
Statik tarama sonucu `src/` genelinde **`158` eşleşen satır (`20` dosya)** tespit edildi:
- **Veri & Katalog:** `Config.luau` (`41` satır: `L48..104` kaynak `MinAge`, `L132–136` ticaret, `L225+` bina `minAge`, `L696–735` `Config.AGES[1..3]`), `ContentCatalog.luau` (`5` satır: `L1472–1500` `IsContentEligible` `minAge`), `EncounterCatalog.luau` (`2` satır: `L119, L170` `minAge = 2`).
- **Erişim Kapıları (6 servis):** `PlayerStateService.luau` (`20` satır: `playerAges`, `GetAge:L1748`, `EvaluateNextAge:L1769`, `TryAdvanceAge:L1861`), `BuildingService.luau` (`L1008, L1042–1051`), `SkillService.luau` (`L19, L32–35`), `RNGService.luau` (`L44, L110–113`), `ResourceService.luau` (`L42, L468–470`), `ProductionService.luau` (`L113, L152–154`), `TradeService.luau` (`L58–59, L124–126`), `EncounterService.luau` (`L848–850, L1545`), `MergeService.luau` (`L88–90`), `DuelService.luau` (`L571, L728–729, L777`).
- **Görsel, Yaşam Döngüsü & UI:** `PlotService.luau` (`ApplyKeepAgeVisual:L550–576`), `WorldSessionService.luau` (`L155, L174, L271`), `Bootstrap.server.luau` (`9` satır: `AdvanceAge` Remote `L38, L918–928` + `SetAgeProvider` bağlantıları `L126–202`), `SocialService.luau` (`9` satır: `age` sıralama kategorisi), `HUDController.client.luau` (`7` satır), `SharedWorldUI.luau` (`2` satır), `StudioTestSuite.luau` (`25` satır).
- **Migrasyon Notu (`DATA_MIGRATION_PLAN.md`):** Eski `activeCivilization.age` alanı **R3**'te `legacyMeta.v03Age` olarak saklanmalı, yeni erişimde kullanılmamalıdır (`U02` kararı: eski Çağ 3 oyuncularının Demir erişim tazmini onay gerektirir).

### 3.3 `IronOre` Kaldırılması & `ProductionService` Dönüşümü (`R03-11`, `M06`, `M18`)
Statik tarama sonucu `src/` genelinde **`221` eşleşen satır (`15` dosya)** tespit edildi:
- **Kaldırılacak Ham Cevher & Eritme Akışı:** `Config.luau` (`14` satır: `RESOURCES.IronOre`, `CURRENCIES`, `IronVein`, `IronMiningCamp`, `IronSmelter`, `SmeltingEfficiency`, `SmelterCapacity`), `RecipeCatalog.luau` (`12` satır — tamamı `SmeltIron`), `EconomyService.luau` (`L2, L77, L175`), `UnitService.luau` (`7` satır), `KingService.luau` (`L80`), `ModifierService.luau` (`5` satır: `GetIronExtractionBonus`, `GetSmeltingSpeedBonus`, `IronOre` toplama/taşıma), `SkillService.luau` (`L52, L55`), `BuildingService.luau` (`L469, L1786`), `HUDController.client.luau` (`6` satır), `SkillTreeUI.luau` (`L11`), `StudioTestSuite.luau` (`79` satır).
- **Yeniden Kullanılacak Altyapı:** `ProductionService.luau` (`664` satır, `59` eşleşme) içindeki `0.5 sn` merkezi iş döngüsü, `OutputPending` doğrulanmış teslimat, `MAX_DELIVERED_JOB_IDS = 64` FIFO halka (`L41–106`) ve bayat medeniyet koruması doğrudan **V0.5 R17 işçisiz özel üretim binaları** ve **R6 ortak iş kuyruğu** tasarım kalıbı olarak yeniden kullanılabilir.
- **Migrasyon Notu (`U02`):** Eski kayıtlardaki `resources.IronOre`, `IronSmelter` binaları ve `productionJobs[].pendingOutputs` **onaylı dönüşüm/tazmin kararı olmadan silinmez**; R3'te kayıpsız karantina + kuru çalışma raporu çıkarılır.

### 3.4 Kayıt Şeması (`Schema v7`), Oturum Kilidi ve Offline Ekonomi (`M06`, `M07`)
- **Mevcut Şema (`PlayerStateService.luau:L22–56, L266–435`):** `SCHEMA_VERSION = 7`, tek atomik DataStore anahtarı `player_<userId>`, Studio izolasyonu `IdleKingdoms_Studio_V1`. `migrateSave` (`L339–435`) v1→v7 idempotent çalışır ve gelecek şemayı (`ver > 7`) reddeder (`L348–350`).
- **Korunacak Güçlü Temeller:** `180 sn` lease oturum kilidi (`L212`), tek-yönlü `saveRevision` fencing (`L1433–1447`, `L1575–1583`), salt-okunur `UpdateAsync` ile önbelleksiz `VerifyAuthoritativeRecord` (`L1674–1693`), `Committed | DefinitiveFailure | Unknown` geçiş state makinesi ve `ReleaseSessionLockOnly` (`L1219–1270`).
- **V0.5 Şema Boşlukları (R3'te hedeflenmeli):**
  - Sabit `kingdomId` yok (`civilizationRunId` her Merge'de değişir).
  - `keepLevel`, `plotSize`, `wall`, `assignmentTemplates`, `armyGroups`, `constructionJobs`, `trainingJobs`, `monuments`, `buffInventory`, `activeBuffs`, `pendingRewards`, `marketQuota`, `pity`, `royalSpinEntitlements`, `daily`, `achievements`, `claimedCollectionSets`, `rewardReceipts`, `purchaseReceipts` alanları henüz yok.
  - `EconomyService.luau` (`228` satır) depo kapasitesi bilmez; `PlayerStateService.computeOfflineGain` (`L441–498`) yalnız `Food` (`8h/%50`, `ALLOW_DEPLETABLE=false`, Gold kapalı) hesaplar.

### 3.5 Koleksiyon 4-Çağ, 6-Nadirlik ve Keep→Irk Birleşimi (`R04-01..12`, `M08`)
- **Nadirlik Farkı:** `ContentCatalog.RARITIES` (`L7–15`) 7 nadirlik içerir (`Secret` order 7); V0.5'te 6 nadirlik (`Common..Mythic`) vardır (`Secret` öğe şu an katalogda kullanılmıyorsa emekliye ayrılır, kullanılıyorsa karantinaya alınır).
- **Sahiplik Veri Yapısı:** `RNGService.luau:L283, L459` `collection[contentId] = true` (boolean) tutar; V0.5'te `collection[itemId] = { stage = 1..4 }` gerekir. Eski boolean kayıtlar R3 migrasyonunda `{ stage = 1 }` olarak kayıpsız çevrilir.
- **Keep → Irk:** `KEEP_VARIANTS` (`Standard`, `Economy`, `Military` — `ContentCatalog.luau:L18–70`) `activeVariant` alanıyla `ModifierService.GetProductionMult`/`GetSoldierCostMult` (`L293–299`) ve `computeOfflineGain` (`L469–471`) içinde kullanılır. R8'de Irk sistemine birleştirilirken çift bonus uygulanmaması zorunludur (`A21`).

---

## 4. Test Envanteri ve Çalıştırılabilirlik Ayrımı (`42` Studio Aksiyonu)

| Konum | Aksiyon Sayısı | Çalıştırma Ortamı | Mevcut Durum |
|---|---:|---|---|
| [Bootstrap.server.luau:L1567–2312](../src/ServerScriptService/Bootstrap.server.luau#L1567-L2312) | 9 | Roblox Studio (`StudioTestHook`) | `P1.1/P2` önceki Studio oturumlarında çalıştı (R2.0'da `StudioTestSuite` altına taşınacak) |
| [StudioTestSuite.luau:L7302–7366](../src/ServerScriptService/Services/StudioTestSuite.luau#L7302-L7366) (`RunP21..RunM2Perf60s`) | 26 | Roblox Studio (`StudioTestHook`) | `P2.1..M2` canlı doğrulandı; M3/G6–G9.4 sonrası tam regresyon **`RuntimeVerificationPending`** |
| [StudioTestSuite.luau:L7354–7366](../src/ServerScriptService/Services/StudioTestSuite.luau#L7354-L7366) (`RunM3VerifySuite`, `RunM3RngDist`, `RunG6..RunG94VerifySuite`) | 7 | Roblox Studio (`StudioTestHook`) | **`RuntimeVerificationPending`** (canlı Luau yürütülmedi) |
| Offline Statik / Rojo / Analitik Betikler (`scratch/*.py` + `rojo build`) | Statik + Python | Studio Dışı (CI / Yerel) | Çalıştırılabilir (`rojo build`, cycle/duplicate/flag/Remote taraması, offline simülasyon); **asla canlı Luau testi yerine geçmez** |

**V0.5 Geçersizleşme Kuralı (`ACCEPTANCE_CRITERIA.md`):** R4 (Age kaldırılması, kısmi Merge), R5 (IronOre kaldırılması, depo cap, offline) ve R8 (4 çağ, Irk) uygulandığında eski V0.3 testlerinin (`RunG7VerifySuite` eritme/Age, `RunM1/M2/M3VerifySuite` tam sıfırlama beklentileri) bir bölümü kasıtlı olarak yeni V0.5 sözleşmeleriyle değiştirilecek; mevcut V0.3 test kayıtları `TEST_BACKLOG.md` içinde tarihsel kanıt olarak korunacaktır.

---

## 5. Büyük Dosyalar İçin Davranış Koruyucu Modülerleştirme Planı (R2 Özeti)

*Ayrıntılı alt görev sırası ve kabul kriterleri `R2_R3_IMPLEMENTATION_PLAN.md` içindedir.*

1. **`Bootstrap.server.luau` (`2.312` satır → `~420` satır koordinatör + 4 iç modül):**
   - `L1552–2312` (`761` satır): `Services/LegacyStudioTests.luau` (yalnız `IsStudio()`).
   - `L311–509` (`199` satır): `ServerModules/StatePayloadBuilder.luau`.
   - `L20–95` + `L238–276` + `L760–1544` (`~900` satır): `ServerModules/RemoteRegistry.luau` + `RemoteRouter.luau` (tüm 65 Remote adı, imzası ve `requireSession`/rate-limit/finite doğrulayıcısı birebir korunur).
2. **`CombatService.luau` (`3.260` satır → `~600` satır dış cephe + 5 iç modül):**
   - `Services/Combat/AttackResolver.luau`: `HasRangedLineOfSight` (`L817–890`), `SelectAreaSecondaryTargets` (`L891–927`), `ApplyAreaDamage` (`L928–1011`) — ileride `DuelService`, `EncounterService`, `WorldBossService` ve R12 karşı-sınıf (`+%25`) için tek ortak hasar çözücüsü.
   - `Services/Combat/SoldierCombat.luau`: asker yaşam döngüsü, hareket, saldırı, WorldBoss tek timer hattı (`L1062–1454`, `L1938–2011`, `L2410–2750`, `L2936–3240`).
   - `Services/Combat/GuardManager.luau`: kamp ve bölge muhafızları (`L616–634`, `L1024–1061`, `L2012–2244`, `L2773–2935`).
   - `Services/Combat/EnemyAI.luau`: mob spawn, `EnemyCamp` karşılık, `CampRaider`, kamp tehdit değerlendiricisi (`L234–615`, `L1455–1814`).
   - `Services/Combat/TowerCombat.luau`: `ArcherTower`/`MageTower` merkezi döngüsü (`L1815–1921`, `L2210–2217`).
   - **Sözleşme:** `CombatService.*` public API'sindeki tüm fonksiyon adları ve imzaları %100 korunur; mevcut tüm çağıranlar ve testler tek satır değişmeden çalışır.
3. **`HUDController.client.luau` (`3.548` satır → `~550` satır koordinatör + 5 UI modülü):**
   - `HUD/TopBarModule.luau` (`L84–175`, `L2384–2481`), `HUD/BuildCampTowerPanels.luau` (`L1041–1615`, `L2726–2969`), `HUD/WorkerArmyPanels.luau` (`L1616–1954`, `L2482–2725`, `L3076–3203`), `HUD/KingEncounterTradePanels.luau` (`L176–796`), `HUD/MergeWorldRngPanels.luau` (`L797–1040`, `L1955–2354`, `L2970–3068`). Sıfır görsel değişiklik.
4. **`PlayerStateService.luau` (`1.903` satır → `~650` satır cephe + 4 iç modül):**
   - `Services/Persistence/ProfileSanitizer.luau` (`L79–336`), `SchemaMigrations.luau` (`L339–439`), `OfflineCalculator.luau` (`L441–502`), `SessionLockStore.luau` (`Load/Save/ReleaseLock/CommitTransition/VerifyAuthoritative`). R3 şema v8 + dayanıklı ödül defteri için temiz taban sağlar.

---

## 6. V0.5 Doküman Entegrasyon Planı & Çakışma Raporu *(Otomatik Üzerine Yazma Yapılmadı)*

`Idle_Kingdoms_V0.5_Dokuman_Paketi.zip` içindeki **10 dosyanın** mevcut depo dosyalarıyla karşılaştırması aşağıdadır. Kullanıcı onayı olmadan hiçbir mevcut V0.3 dokümanı silinmedi veya üzerine yazılmadı.

### 6.1 İsim Çakışmaları ve Semantik Örtüşmeler
| V0.5 Paketi Dosyası | Mevcut Depo Durumu | Çakışma Türü | Önerilen Güvenli Entegrasyon Yolu |
|---|---|---|---|
| `README.md` | Kök [README.md](../README.md) (88 satır; G8 döneminden kalma eski özet) | **Doğrudan İsim Çakışması** | Paket `README.md` içeriğini `docs/v0.5/README.md` olarak ekle; kök `README.md` üzerine yazma — kök `README.md` yalnız V0.3 baseline (`v0.3-mechanics-baseline`) + V0.5 tasarım paketine bağlantı verecek şekilde kontrollü diff ile güncellensin. |
| `docs/SYSTEM_DEPENDENCY_MAP.md` | [docs/SYSTEM_DEPENDENCY_MAP.md](SYSTEM_DEPENDENCY_MAP.md) (163 satır; gerçek V0.3 G9.4 haritası) | **Doğrudan İsim Çakışması (KRİTİK)** | **ÜZERİNE YAZMA!** Mevcut V0.3 haritası korunsun (veya `docs/v0.3-archive/` değil, mevcut yolunda V0.3 baseline etiketiyle bırakılsın); V0.5 öneri haritası `docs/v0.5/SYSTEM_DEPENDENCY_MAP.md` olarak eklensin; gerçek kod doğrulamalı harita [docs/V05_ACTUAL_DEPENDENCY_MAP.md](V05_ACTUAL_DEPENDENCY_MAP.md) olarak referans alınsın. |
| `docs/DESIGN_DECISIONS.md` | [docs/DECISIONS.md](DECISIONS.md) (`DEC-001..DEC-050`) | Semantik Örtüşme | İki dosya ayrı kalır: `docs/DECISIONS.md` (V0.3 tarihsel `DEC-001..050`) dokunulmadan korunur; `docs/v0.5/DESIGN_DECISIONS.md` (`R01..R10`) V0.5 ana karar defteri olarak eklenir ve `DECISIONS.md` sonuna tek bir yönlendirme notu konur. |
| `docs/BALANCE_PLAN.md` | [docs/BALANCE_BACKLOG.md](BALANCE_BACKLOG.md) | Semantik Örtüşme | `docs/BALANCE_BACKLOG.md` (V0.3 ölçümleri) silinmeden korunur; `docs/v0.5/BALANCE_PLAN.md` eklenir ve eski backlog maddeleri `Geçersiz / Taşındı / Yeniden Ölçülecek` olarak etiketlenir. |
| `docs/ACCEPTANCE_CRITERIA.md` | [docs/QA_COVERAGE_MATRIX.md](QA_COVERAGE_MATRIX.md) & [docs/TEST_BACKLOG.md](TEST_BACKLOG.md) | Semantik Örtüşme | `QA_COVERAGE_MATRIX.md` ve `TEST_BACKLOG.md` aynen korunur (V0.3 `RuntimeVerificationPending` kanıtları silinmez); `docs/v0.5/ACCEPTANCE_CRITERIA.md` (`A01..A58`) ayrı eklenir. |
| `docs/GAME_DESIGN_V0.5.md` | `GAME_DESIGN_V0.2.md`, `GAME_DESIGN_V0.3.md` | Çakışma Yok | `docs/v0.5/GAME_DESIGN_V0.5.md` (veya `docs/GAME_DESIGN_V0.5.md`) olarak eklenir; V0.2 ve V0.3 korunur. |
| `docs/MECHANICS_SPECIFICATION.md` | Çakışma yok | Çakışma Yok | `docs/v0.5/MECHANICS_SPECIFICATION.md` |
| `docs/DATA_MIGRATION_PLAN.md` | Çakışma yok | Çakışma Yok | `docs/v0.5/DATA_MIGRATION_PLAN.md` |
| `docs/REVISION_ROADMAP.md` | Çakışma yok | Çakışma Yok | `docs/v0.5/REVISION_ROADMAP.md` |
| `docs/DEFERRED_FEATURES.md` | Çakışma yok | Çakışma Yok | `docs/v0.5/DEFERRED_FEATURES.md` |

### 6.2 Önerilen Entegrasyon Yapısı (Kullanıcı Onayı Bekler)
```text
docs/
  (Mevcut 17 V0.3 dokümanı — HİÇBİRİ SİLİNMEZ, HİÇBİRİ KÖRLEMESİNE ÜZERİNE YAZILMAZ)
  R1_CODE_AUDIT.md                # Bu R1 denetim raporu (oluşturuldu)
  V05_CHANGE_MATRIX.md            # V0.3 -> V0.5 değişiklik etki matrisi (oluşturuldu)
  V05_ACTUAL_DEPENDENCY_MAP.md    # Gerçek kod bağımlılık & yaşam döngüsü haritası (oluşturuldu)
  R2_R3_IMPLEMENTATION_PLAN.md    # R2 ve R3 uygulama planı (oluşturuldu)
  v0.5/                           # (Kullanıcı onayından sonra paketten kopyalanacak 10 dosya)
    README.md
    GAME_DESIGN_V0.5.md
    DESIGN_DECISIONS.md
    MECHANICS_SPECIFICATION.md
    SYSTEM_DEPENDENCY_MAP.md      # V0.5 hedef mimari önerisi (V0.3 haritasıyla çakışmaz)
    DATA_MIGRATION_PLAN.md
    BALANCE_PLAN.md
    REVISION_ROADMAP.md
    ACCEPTANCE_CRITERIA.md
    DEFERRED_FEATURES.md
```
**Avantaj:** Sıfır dosya çakışması, sıfır veri/tarihçe kaybı, tek commit ile temiz diff ve V0.3 ile V0.5 belgeleri arasında net sürüm sınırı.
