# Idle Kingdoms V0.5 — R2 & R3 Ayrıntılı Uygulama Planı (`R2_R3_IMPLEMENTATION_PLAN.md`)

**Tarih:** 2026-12-13 · **Durum:** Faz R2 (`R2.0`–`R2.3`) ve Faz R3 `R3.0` (`17548ed`) + `R3.1` (`1286f7c`) + **`R3.1.1` (`9130e40`, `R3.1-F01..F04`)** + **`R3.2` (Migrasyon Motoru & Dry-Run)** offline/statik düzeyde tamamlandı (`R3.3` kullanıcı onayı bekler; aktif şema hâlâ `SCHEMA_VERSION = 7`, `F05` açık).  
**Referans:** `v0.3-mechanics-baseline` (`24797e1`) · Freeze (`7212bc7`) · **Geliştirme Dalı:** `development/v0.5`.

---

## 0. Ön Koşul Kararlar ve Çalışma Politikası

1. **Git Dal Stratejisi (ONAYLANDI):**
   - `main` (`7212bc7`) ve `v0.3-mechanics-baseline` etiketi (`24797e1`) değiştirilmeden korunur.
   - V0.5 geliştirmeleri `7212bc7` üzerinden açılan `development/v0.5` dalında aşamalı yürütülür; kullanıcı onayı olmadan `main`'e merge yapılmaz.
2. **V0.5 Doküman Entegrasyonu (TAMAMLANDI — R1 Kapanışı):**
   - 10 paket dosyası `docs/v0.5/` altına eklendi; mevcut 17 V0.3 dokümanı (`docs/SYSTEM_DEPENDENCY_MAP.md`, `docs/DECISIONS.md`, `docs/TEST_BACKLOG.md`, `docs/BALANCE_BACKLOG.md` dahil) silinmeden ve üzerine yazılmadan korundu.
3. **R3 Migrasyon Blocker Kararları (`DEFERRED_FEATURES.md` `U02`, `U03`, `U05` — ONAYLANDI 2026-12-13):**
   - Kullanıcı `U02` (8 karar), `U03` (4 karar) ve `U05` (1 karar) olmak üzere **13 politikanın tamamını** onayladı (bkz. [MIGRATION_POLICY.md](v0.5/MIGRATION_POLICY.md)).
   - Gerçek V0.3 Keep varyant kimlikleri `Standard`, `Economy`, `Military` olup sırasıyla `İnsan`, `Cüce`, `Ork` (stage 1) olarak eşlenecektir. Henüz onaylanmamış sayısal denge parametreleri (`U01`, `U04`, `U06–U27`) açık tutulmaya devam eder.
4. **Değişmez Güvenlik Kuralları:**
   - Tüm **9** üretim güvenlik bayrağı (`8` prod gate + `ALLOW_DEPLETABLE`) `false` kalır.
   - Yeni premium satış/ürün açılmaz (`R23`'e kadar kapalı).
   - Roblox Studio Play başlatılmaz; her commit sonrası `rojo build` + statik cycle/duplicate/Remote/flag taraması + offline fixture testleri çalıştırılır; canlı Luau doğrulaması gereken tüm yeni testler **`RuntimeVerificationPending`** olarak `TEST_BACKLOG.md` içine kaydedilir.

---

## 1. Faz R2 — Davranış Koruyucu Modülerleştirme

**Amaç:** V0.5 mekaniklerine (kalıcı köy, inşaat kuyruğu, karşı-sınıf savaş, 8 oyunculu dünya) başlamadan önce 4 monolit dosyanın sorumluluklarını dış API, Remote adı ve çalışma zamanı davranışını **sıfır değişiklikle** bölerek tek büyük rewrite riskini ortadan kaldırmak.

### R2.0 — `Bootstrap.server.luau` Temizliği ve Remote Yönlendirici Ayrımı
- **Kapsam:** [Bootstrap.server.luau](../src/ServerScriptService/Bootstrap.server.luau) (`2.312` satır → `~420` satır).
- **Hedef Yeni Modüller (Rojo `src/ServerScriptService/ServerModules/`):**
  1. `Services/LegacyStudioTests.luau` — `Bootstrap:L1552–2312` içindeki 9 inline Studio test eylemini (`AddResources`, `TestOfflineMath`, `SimulateTwoPlayerT11AndCleanup`, `RunP11*`, `RunP2*`, `RunPerf20Workers`) yalnız `RunService:IsStudio()` altında çağrılacak şekilde ayır.
  2. `ServerModules/RemoteRegistry.luau` — `L20–95` (`65` Remote oluşturma/erişim) ve ortak doğrulayıcılar (`isFiniteNumber`, `isFiniteVector3`, `checkRemoteRateLimit`, `requireSession`).
  3. `ServerModules/StatePayloadBuilder.luau` — `L311–509` (`buildStatePayload`, `buildLeaderboardPayload`, `pushState`, `broadcastLeaderboard`).
  4. `ServerModules/RemoteRouter.luau` — `L760–1544` (`61` `OnServerInvoke` + `1` `OnServerEvent` bağlayıcısı).
- **Korunan Sözleşmeler:** 65 Remote adı/türü/parametre sırası, `isCombatSessionValid`, `OnSessionLost` tek-oyuncu dondurma, `onPlayerAdded`/`onPlayerRemoving`/`BindToClose`/`120s` autosave sırası ve `StudioTestHook` eylem adları %100 aynı kalır.
- **Doğrulama (`A01`):** `rojo build` exit `0`, statik taramada tam `65` Remote + `0` döngüsel `require` + `0` duplicate fonksiyon + `9/9` bayrak `false`.
- **Geri Dönüş:** Tek atomik commit (`refactor(r2.0): extract Bootstrap RemoteRouter, StatePayloadBuilder, and LegacyStudioTests`); `git revert` ile 1 adımda geri alınabilir.

### R2.1 — `CombatService.luau` Modülerleştirmesi ve Ortak `AttackResolver`
- **Kapsam:** [CombatService.luau](../src/ServerScriptService/Services/CombatService.luau) (`3.260` satır → `~600` satır dış cephe + `5` alt modül `Services/Combat/`).
- **Hedef Yeni Modüller:**
  1. `Services/Combat/AttackResolver.luau` — `buildRangedLosExcludeList`, `HasRangedLineOfSight` (`L817–890`), `SelectAreaSecondaryTargets` (`L891–927`), `ApplyAreaDamage` (`L928–1011`). *(R12 karşı-sınıf `+%25`, R15/R16/R19 ortak hasar zemini.)*
  2. `Services/Combat/SoldierCombat.luau` — `spawnSoldierModel`, `assignSoldierPath`/`stepSoldierMove`, asker `stepCombat` bloğu (`L1062–1454`), `createSoldierRecord`, `TrainSoldier`, `IssueCommand`/`IssueSquadCommand`, `CommandSoldiersAttackWorldBoss`, `DismissSoldier`, `GetValidatedDuelSoldierSnapshot`.
  3. `Services/Combat/GuardManager.luau` — `computeGuardPost`, `findGuardThreat*`, `transitionGuardReturn`, kamp muhafızları (`L2012–2244`) ve bölge muhafızları (`L2773–2935`, `F03` fiziksel mesafe + plot dışı kontrolü korunur).
  4. `Services/Combat/EnemyAI.luau` — `spawnMobRecord`, `Init`, `SpawnManagedMob`/`RemoveManagedMob`/`DamageMob`/`FindNearestAliveMob`, `EnemyCamp` karşılık (`L1455–1496`), açık dünya mob & `CampRaider` (`L1497–1760`) ve kamp tehdit değerlendiricisi (`L1761–1814`).
  5. `Services/Combat/TowerCombat.luau` — `ArcherTower`/`MageTower` merkezi döngüsü (`L1815–1921`) ve `ClearTowerState` (`L2210–2217`).
- **Korunan Sözleşmeler:** Tek `RunService.Heartbeat` döngüsü (`CombatService.Start`), tüm public `CombatService.*` fonksiyon imzaları, `F02` tek WorldBoss timer hattı, `F03` bölge muhafızı mesafe doğrulaması, `G9.3-C` terhis ve `DuelService` snapshot sözleşmesi birebir korunur.
- **Doğrulama (`A01`):** `rojo build` exit `0`, public export diff = `0` eksik sembol, `0` döngüsel `require`, tüm `CombatService.*` çağıranları (`Bootstrap`, `KingService`, `DuelService`, `EncounterService`, `MergeService`, `TerritoryService`, `WorldBossService`, `SocialService`, `PlayerStateService`, `WorldSessionService`, `StudioTestSuite`) statik imza eşleşmesi PASS. Canlı Studio regresyonları (`RunM2/M3/G8/G9VerifySuite`) `RuntimeVerificationPending`.
- **Geri Dönüş:** Tek atomik commit (`refactor(r2.1): split CombatService into AttackResolver, Soldier, Guard, Enemy, Tower modules`).

### R2.2 — `HUDController.client.luau` Panel Ayrımı
- **Kapsam:** [HUDController.client.luau](../src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau) (`3.548` satır → `~550` satır koordinatör + `5` modül `StarterPlayerScripts/HUD/`).
- **Hedef Yeni Modüller:** `TopBarModule.luau`, `BuildCampTowerPanels.luau`, `WorkerArmyPanels.luau`, `KingEncounterTradePanels.luau`, `MergeWorldRngPanels.luau`.
- **Korunan Sözleşmeler:** Mevcut `CollectionUI`, `SkillTreeUI`, `SharedWorldUI` çağrıları, tüm Remote adları, buton/panel davranışları birebir korunur; görsel tasarım veya mobil yenileme **yapılmaz** (`R21` kapsamı).
- **Doğrulama (`A01`):** `rojo build` exit `0`, istemci Remote adları sunucu `RemoteRegistry` ile 1:1 eşleşme kontrolü, `0` cycle/duplicate.
- **Geri Dönüş:** Tek atomik commit (`refactor(r2.2): extract HUDController panel modules without UI behavior changes`).

### R2.3 — `PlayerStateService.luau` İç Modül Ayrımı (Schema v7 Değişmeden)
- **Kapsam:** [PlayerStateService.luau](../src/ServerScriptService/Services/PlayerStateService.luau) (`1.903` satır → `~650` satır cephe + `4` alt modül `Services/Persistence/`).
- **Hedef Yeni Modüller:** `ProfileSanitizer.luau` (`L79–336`), `SchemaMigrations.luau` (`L339–439`), `OfflineCalculator.luau` (`L441–502`), `SessionLockStore.luau` (DataStore `UpdateAsync` lock/save/verify/commit).
- **Korunan Sözleşmeler:** `SCHEMA_VERSION = 7` ve DataStore anahtar formatı (`player_<userId>`) R2 boyunca **değişmez**; tüm public `PlayerStateService.*` fonksiyonları birebir korunur.
- **Doğrulama (`A01`):** `rojo build` exit `0`, tüm `PlayerStateService.*` çağıranları statik imza doğrulaması PASS, `0` cycle/duplicate.
- **R2 Çıkış Kapısı:** Dış API/Remote/şema değişmeden 4 büyük dosyanın ayrılmış olması, `rojo build` OK, `0` cycle, `0` duplicate, `9/9` bayrak `false`.

---

## 2. Faz R3 — Kalıcı Krallık Şeması, Oturum Fencing, Migrasyon ve `F05`/Arena/Makbuz Dayanıklılığı

**Amaç:** V0.5'in tüm sonraki aşamalarının (R4 Kale/Merge, R5 Ekonomi/Depo, R6 İnşaat, R7 Köy/Görevler, R8 Koleksiyon Çağları, R11 5 dk Rejoin, R23 Premium) üzerine oturacağı kararlı `Schema v8` veri sözleşmesini, kayıpsız `v1..v7 → v8` migrasyonunu ve **`R1-F01` + `F05` + Arena/Makbuz dayanıklı yazım katmanını** kurmak.

**Ön Koşul:** R2 çıkış kapısı PASS + kullanıcı tarafından `U02` (ve ilgili `U03`/`U05` şema sınırları) onayı.

### R3.0 — Acil V0.3 Kalıcılık Düzeltmeleri (`R1-F01` & `F10`), Ortak Profil Sözleşmesi ve Schema v1–v7 Fixture Kilidi
- **Önemli Kural:** `R1-F01` düzeltmesi yalnızca `CommitCivilizationTransition` (`L1648–1657`) içine eksik üç alanı kopyalamakla sınırlı tutulmaz; profil alanlarının kod genelindeki tekrarı kökten ortadan kaldırılır ve **Schema v8 migrasyonu bu dilimde uygulanmaz** (`R3.1–R3.2` kapsamı).
- **Kapsam:**
  1. **Ortak Profil Sözleşmesi (Tek Kaynak — `R1-F01` Kök Çözümü):** `PlayerStateService.luau` içindeki tüm profil üretim/kopyalama/normalizasyon noktaları (`AddPlayerXP:L821–834`, `GetPersistentProfile:L910–940`, `LoadPlayer:L1134–1146` & `L1168–1180`, `buildPersistentProfilePayload:L1273–1299`, `CommitCivilizationTransition:L1648–1657`, `SyncFromAuthoritativeRecord:L1707–1719` ve `ensureProfileDefaults:L266–304`) denetlenir ve tek ortak `buildDefaultPersistentProfile()` + `cloneAndSanitizePersistentProfile(raw)` sözleşmesine bağlanır; böylece gelecekte eklenecek hiçbir kalıcı alan bir yaşam döngüsü yolunda sessizce düşürülemez.
  2. **`F10` Düzeltmesi:** `ProfileSanitizer.ensureProfileDefaults` içindeki varsayılan standart koleksiyon listesinin `ContentCatalog` tek kaynağından (`StandardArcher`, `StandardMage`, `StandardArcherTower`, `StandardMageTower` dahil) doldurulması.
  3. **Offline Fixture Kütüphanesi:** `v1..v7` + G9.4 `arenaStats` + pending `IronSmelter` + gelecek şema (`v99`) + bozuk tablo fixture'ları (salt okunur test verisi; üretim DataStore'a asla dokunulmaz).
- **Zorunlu R3.0 Regresyon Senaryoları (`A02`, `A03`, `A53`):**
  1. Dolu düello (`duelStats`) ve Arena (`arenaStats`) istatistikleriyle `Merge`.
  2. Dolu düello ve Arena istatistikleriyle `NewWorld`.
  3. Başarılı commit sonrası bellek içi RAM (`persistentProfiles[userId]`) ve kalıcı DataStore kaydı tutarlılığı.
  4. `Unknown` transition reconciliation (`VerifyAuthoritativeRecord` + `SyncFromAuthoritativeRecord`).
  5. Geçiş sonrası `SavePlayer` ve temiz `LoadPlayer` yeniden yüklemesi.
  6. İşlenmiş düello kimliklerinin (`recentDuelIds`, mod-kapsamlı `ArmyDuel:` / `CollectionArena:` anahtarları dahil) korunması ve mükerrer sonuçların reddedilmesi.

### R3.1 — Hedef `Schema v8` Sözleşmesi (`profile + kingdom + operations + legacyMeta`) — **TAMAMLANDI (İzole, Aktif Şema Hâlâ v7)**
- **Kapsam:** [SchemaV8.luau](../src/ServerScriptService/Services/Persistence/SchemaV8.luau) (`SCHEMA_VERSION = 8`, aktif çalışma zamanına bağlanmadı — `SchemaMigrations.SCHEMA_VERSION = 7` korundu), [SCHEMA_V8_SPECIFICATION.md](v0.5/SCHEMA_V8_SPECIFICATION.md), [MIGRATION_POLICY.md](v0.5/MIGRATION_POLICY.md), `R3.1-H` tek kanonik starter resolver (`Config.RNG.GetStarterCollection`) ve [schema_v8_contract_tests.luau](../tests/offline/schema_v8_contract_tests.luau) (25 senaryo / `135/135` offline sözleşme testi PASS).
- **Kapsam:** `SCHEMA_VERSION = 8` tanımı (`Services/Persistence/SchemaV8.luau`):
  - **`profile`:** `mergeCount`, `kingLevel`/`kingXP` (eski `playerLevel`/`playerXP` uyumlu), `collection: { [itemId]: { stage: number } }` (+ geriye uyumlu okuma adaptörü), `activeRaceId`, `activeKingId`, `equipment`, `shards`, `pity: { goldWheel, royalWheel }`, `royalSpinEntitlements`, `dungeon: { highestFloor, firstClears, bestTimes }`, `achievements`, `claimedCollectionSets`, `duelStats`, `arenaStats`, `daily`, `rankingCounters`, `permanentUnlocks`.
  - **`kingdom`:** kararlı **`kingdomId`** (Merge'de değişmez), `generation`, `keepLevel` (varsayılan `1`), `plotSize` (varsayılan `12`), `buildings` (yerel `gx, gz, level, variantId`), `wall`, `skillTree`, `resources` (W/S/F/G/Iron), `workers`, `soldiers`, `assignmentTemplates`, `armyGroups`, `constructionJobs`, `trainingJobs`, `monuments`, `buffInventory`, `activeBuffs`, `offlineSnapshot`, `lastAccountedAt`, `pendingRewards`, `marketQuota`, `mergeProtectionUntil`.
  - **`operations`:** `sessionFence` (`sessionId`, `sessionLockExpiresAt`, `serverWorldRunId`), `saveRevision`, `recentTransitions`, `rewardReceipts`, `duelReceipts`, `purchaseReceipts` (kalıcı, kısa FIFO ile silinmeyen yapı).
  - **`legacyMeta` / `quarantine`:** Eski `v03Age`, `v03IronOre`, `v03Smelters`, `v03PendingOutputs`, `v03HighestTowerFloor`, `v03EncounterFirstClears`, bilinmeyen içerik ID'leri — **sıfır veri kaybı** garantisiyle saklanır.
- **Bağımlılık Notu (`REVISION_ROADMAP.md`):** `constructionJobs`, `trainingJobs`, `assignmentTemplates`, `pendingRewards`, `purchaseReceipts` alanlarının R3'te tanımlanması R6/R7/R17/R23'te gereksiz şema sürüm artışını (`schema churn`) önler.

### R3.2 — Deterministik & İdempotent `v1..v7 → v8` Migrasyon Motoru — **TAMAMLANDI (İzole, Aktif Şema Hâlâ v7)**
- **Uygulanan Varlıklar:** [SchemaV8Migration.luau](../src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau) (`MigrateToV8`, `BuildMigrationManifest`, `ValidateMigrationResult`, `ComputeCanonicalChecksum`), [migrate_v8_dryrun.luau](../tools/migrate_v8_dryrun.luau) (`total=13, migrated_ok=10, expected_rejected=3, unexpected_failures=0`) ve [schema_v8_migration_tests.luau](../tests/offline/schema_v8_migration_tests.luau) (`114/114` PASS).
- **Kapsam:** `Services/Persistence/SchemaMigrations.luau` (`SCHEMA_VERSION = 7` korundu; R3.2 izole `SchemaV8Migration.luau` üzerinden yürütüldü):
  - Zincir: `v1 → v2 → ... → v7 → v8`.
  - İdempotence: `migrate(migrate(x)) == migrate(x)` (uydurma rastgele GUID yerine deterministik/korunmuş ID üretimi; yeni `kingdomId` yalnız eksikse tek sefer üretilir).
  - Gelecek sürüm koruması: `schemaVersion > 8` kesinlikle reddedilir, mevcut kayıt üzerine yazılmaz.
  - Eski `boolean` `collection[id] = true` → `{ stage = 1 }`; bilinmeyen ID'ler `quarantine` alanında korunur.
  - `U02` onaylı kurallarına göre `Age`, `IronOre`/`IronSmelter`, `KeepVariant` ve `BattleTower` eski alanlarının `legacyMeta` + hedef alanlara kayıpsız aktarımı.
- **Kabul (`A02`):** Offline kuru çalışma (dry-run) betiği ile 10+ fixture'da sıfır veri kaybı, tekrar migrasyonda 0 diff, `v9` reddi ve `checksum`/fark raporu.

### R3.3 — Dayanıklı Ödül, Arena ve Makbuz Mutasyon Katmanı (`F05` Çözüm Mimarisi)
- **Kapsam:** `Services/Persistence/DurableSettlement.luau` + `PlayerStateService` tek oyuncu mutasyon koordinatörü:
  1. **Tek Oyuncu Mutasyon Sıralayıcısı:** `SavePlayer`, `CommitTransition`, `CommitDurableReward`, `CommitArenaResult`, `CommitPurchaseReceipt` aynı oyuncu için çakışmadan seri çalışır (`per-player mutation queue / lock`).
  2. **Dayanıklı Ödül & Arena İşlemi (`F05` Kapatma Tasarımı):**
     - Ödül/Arena sonucu artık yalnız RAM'de uygulanıp sonradan `SavePlayer`'a bırakılmaz; kararlı `operationId`/`rewardId` + sonuç snapshot'ı ile **`UpdateAsync` içinde atomik olarak** (`operations.rewardReceipts[rewardId]` / `operations.duelReceipts[mode:runId]` + cüzdan/pending/stats + `saveRevision+1`) işlenir; RAM yalnız `Committed` (veya `Unknown` sonrası `VerifyAuthoritativeRecord` ile onay) durumunda kesinleşir.
     - Çökme commit öncesi olursa ödül DataStore'a hiç yazılmamıştır (çift ödül yok); commit sonrası olursa `rewardReceipts` içinde kayıtlıdır (yeniden denemede aynı sonuç döner, çift ödül yok).
     - `EncounterService` ve `WorldBossService`'teki RAM-only `pendingPersistRewardIds` yerini bu dayanıklı deftere bırakır; çok oyunculu boss ödülleri her oyuncu için bağımsız idempotent yürütülür.
  3. **`ProcessReceipt` İskeleti (`R23`'e Hazırlık — Satış KAPALI):** `operations.purchaseReceipts` dayanıklı tekilleştirme sözleşmesi tanımlanır (`PurchaseGranted` yalnız dayanıklı `Committed` sonrası); tüm gerçek satış/Marketplace entegrasyonu `R23`'e kadar kapalıdır.
- **Kabul (`A04`, `A53`):** Enjekte `PreWriteCrash`, `PostWriteTimeout (Unknown)`, `DuplicateRewardId`, `DuplicateArenaResult`, `StaleSession`, `ConcurrentMerge` senaryolarında çift ödül/istatistik veya kayıp yok. *(Offline + enjekte hata testleri R3'te; gerçek izole DataStore doğrulaması R20'de.)*

### R3.4 — Cross-Server Session Fence, 5 Dk Rejoin Kontratı ve R3 Kabul Paketi
- **Kapsam:**
  - `WorldSessionService` + `SessionLockStore`: `serverWorldRunId` + `sessionId` + `saveRevision` fencing; aynı sunucuda 5 dk dış varlık rezervi için sunucu-içi rezerv defteri ve başka sunucu oturum açtığında eski rezervin mutasyon yapmasını engelleyen fence sözleşmesi (`M11`, tam dış dünya bağlantısı R11'de).
  - `StudioTestSuite` içine `RunR3VerifySuite` (`A02`, `A03`, `A04` + `R1-F01` regresyonu) eklenmesi.
  - `TEST_BACKLOG.md` & `PROJECT_STATUS.md` güncellemesi (`Offline Doğrulandı` vs `RuntimeVerificationPending` ayrımıyla).
- **R3 Çıkış Kapısı (`A01–A04`):**
  - Offline: `rojo build` exit `0`, `0` cycle, `0` duplicate, `9/9` güvenlik bayrağı `false`, tüm `v1..v7 → v8` migrasyon & idempotence & `F05`/stale-session/unknown-reconcile fixture testleri PASS.
  - Canlı Studio / Gerçek İzole DataStore (`RunR3VerifySuite`, `DS` & `M` ortamı): **`RuntimeVerificationPending`** olarak `TEST_BACKLOG.md` içine kayıtlı; **`F05` canlı Studio/DataStore kanıtı tamamlanana kadar üretimde çözülmüş sayılmaz** ve hiçbir prod bayrağı açılmaz.

---

## 3. Uygulama Sırası ve Geri Dönüş Haritası

| Sıra | Alt Dilim | Bağımlılık | Risk | Geri Dönüş Noktası |
|---|---|---|---|---|
| 1 | *(Opsiyonel Hazırlık)* V0.5 dokümanlarını `docs/v0.5/` altına entegre et + geliştirme dalı aç | Kullanıcı onayı | Çok düşük | Commit revert / dal silme |
| 2 | **R2.0** `Bootstrap.server.luau` bölme | Dal açılışı | Düşük | Tek commit revert |
| 3 | **R2.1** `CombatService.luau` bölme + `AttackResolver` | R2.0 | Orta | Tek commit revert |
| 4 | **R2.2** `HUDController.client.luau` bölme | R2.0 | Düşük | Tek commit revert |
| 5 | **R2.3** `PlayerStateService.luau` iç bölme (Schema v7) | R2.0 | Orta | Tek commit revert |
| 6 | **R3.0** `R1-F01` & `F10` düzeltmesi + v1–v7 fixture | R2.3 | Düşük | Tek commit revert |
| 7 | **R3.1** `Schema v8` veri sözleşmesi | R3.0 + `U02/U03/U05` onayı | Orta | Tek commit revert (izole store) |
| 8 | **R3.2** `v1..v7 → v8` migrasyon + dry-run raporu | R3.1 | Orta | Tek commit revert |
| 9 | **R3.3** Dayanıklı ödül / Arena / makbuz katmanı (`F05`) — *Tamamlandı (Offline/Statik İzole Çekirdek, `DURABLE_SETTLEMENT_SPECIFICATION.md`)* | R3.2 | Yüksek | Tek commit revert |
| 10 | **R3.4** Session fence / rejoin kontratı + `RunR3VerifySuite` — *Tamamlandı (`OfflineVerified`; `RuntimeVerificationPending` · `ProductionActivationBlocked`)* | R3.3 | Orta | Tek commit revert |

---

## 4. R3 Çıkış Kapısı Durumu (`A01–A04`)

| Kriter | Offline/Statik (`O`) | Canlı Studio / DataStore (`S/DS/M`) | Üretim Aktivasyonu |
|---|---|---|---|
| **A01** | `OfflineVerified` (`59/59` src, `Rojo exit=0`, `0` cycle, `0` duplicate) | `RuntimeVerificationPending` | `ProductionActivationBlocked` (`9/9` bayrak `false`) |
| **A02** | `OfflineVerified` (13 fixture, `10/13` loss=0 idempotent, `3/13` ret, `137` assertion) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A03** | `OfflineVerified` (`SessionFenceRejoin` + `DurableSettlement` + `RunR3VerifySuite`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A04** | `OfflineVerified` (`144` assertion; A1–A3 kapalı) | `RuntimeVerificationPending` | `ProductionActivationBlocked` (`F05 W6` + `R3.3.1-TD01`) |
