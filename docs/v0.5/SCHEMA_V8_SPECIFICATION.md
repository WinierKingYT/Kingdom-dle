# Idle Kingdoms V0.5 — Schema v8 Veri Sözleşmesi ve Sahiplik Spesifikasyonu (`SCHEMA_V8_SPECIFICATION.md`)

**Tarih:** 2026-12-13 · **Aşama:** R3.1 / **R3.1.1 Güvenlik Kapanışı** / **R3.2 Migrasyon Motoru** (**Henüz Aktif Değil**)  
**Referans Modüller:** [SchemaV8.luau](../../src/ServerScriptService/Services/Persistence/SchemaV8.luau) (`SCHEMA_VERSION = 8`) · [SchemaV8Migration.luau](../../src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau)  
**Aktif Çalışma Zamanı Şeması:** `SchemaMigrations.SCHEMA_VERSION = 7` (**değiştirilmedi**; `src/` içinde hiçbir çalışma zamanı dosyası `SchemaV8` veya `SchemaV8Migration` modüllerini `require` etmez).  
**Politika Sürümü:** `V0.5-R3.1-U02-U03-U05` · **İlgili Belge:** [MIGRATION_POLICY.md](MIGRATION_POLICY.md)

---

## 1. R3.1-A — Mevcut Schema v7 Gerçek Kaynak Kodu Denetimi (17 Servis)

Aşağıdaki tablo yalnızca tasarım belgelerinden değil, doğrudan `src/ServerScriptService/Services/` altındaki `PlayerStateService`, `ProfileSanitizer`, `SchemaMigrations`, `SessionLockStore`, `OfflineCalculator`, `RNGService`, `EconomyService`, `BuildingService`, `UnitService`, `CombatService` (`SoldierCombat`), `SkillService`, `ProductionService`, `PassiveIncomeService`, `WorldSessionService`, `EncounterService`, `DuelService`, `TerritoryService` ve `WorldBossService` gerçek serileştirme/yükleme kodlarından çıkarılmıştır.

### 1.1 Üst Düzey Kayıt & Oturum Alanları (`SessionLockStore.SavePlayer:L322–333`)

| v7 Kaynak Alanı | Veri Tipi | Mevcut Yetkili Sahip | Hedef Schema v8 Alanı | Politika | Runtime Bağımlılıkları | Migrasyon Aşaması | Bilinmeyen Veri Davranışı |
|---|---|---|---|---|---|---|---|
| `schemaVersion` | `number` (`7`) | `SchemaMigrations` | `schemaVersion` (`8`) | `v1..v7 → v8` yükselt | `SessionLockStore.LoadPlayer` | R3.2 | `>8` veya geçersiz reddedilir |
| `sessionId` | `string?` | `PlayerStateService` (`state.sessionIds`) | `operations.sessionFence.sessionId` | Koru | `SessionLockStore`, `WorldSessionService` | R3.2 / R3.4 | `nil` sanitize |
| `sessionLockExpiresAt` | `number` | `SessionLockStore` (`TTL = 180s`) | `operations.sessionFence.sessionLockExpiresAt` | Koru | `SessionLockStore` | R3.2 / R3.4 | `<0/NaN/Inf → 0` |
| `saveRevision` | `number` | `PlayerStateService` (`state.sessionRevisions`) | `operations.saveRevision` | Koru | `SessionLockStore` | R3.2 | `<0/NaN/Inf → 0` |
| `lastSavedAt` | `number` | `SessionLockStore` | `kingdom.lastAccountedAt` | Koru (zaman damgası) | `OfflineCalculator` | R3.2 | `<0/NaN/Inf → 0` |
| `lastTransitionId`, `lastTransitionReason`, `recentTransitionIds` | `string?`, `string?`, `{string}` (cap 12) | `PlayerStateService` (`state.lastTransitions`) | `operations.recentTransitions` | Dönüştür & koru | `WorldSessionService`, `SessionLockStore` | R3.2 | Karantina (`legacyMeta.unmappedFields`) |

### 1.2 `persistentProfile` Alanları (`ProfileSanitizer.luau` & `RNGService.Serialize:L271–289`)

| v7 Kaynak Alanı | Veri Tipi | Mevcut Yetkili Sahip | Hedef Schema v8 Alanı | Politika | Runtime Bağımlılıkları | Migrasyon Aşaması | Bilinmeyen Veri Davranışı |
|---|---|---|---|---|---|---|---|
| `mergeCount` | `number` | `PlayerStateService` | `profile.mergeCount` | Aynen koru (U02 #2: Age 3 artırmaz) | `MergeService`, `BuildingService`, `DuelService` | R3.2 | `<0/NaN/Inf → 0`, üst kırpma yok |
| `playerLevel` | `number` (`1..50`) | `PlayerStateService` | `profile.kingLevel` | Aynen koru (düşürme/kırpma yok) | `ModifierService`, `KingService` | R3.2 | `<1/NaN/Inf → 1`, üst kırpma yok |
| `playerXP` | `number` | `PlayerStateService` | `profile.kingXP` | Aynen koru | `EncounterService`, `WorldBossService` | R3.2 | `<0/NaN/Inf → 0` |
| `highestTowerFloor` | `number` | `PlayerStateService` | `profile.dungeon.highestFloor` + `profile.legacyEntitlements.battleTowerLegacyMapping` + `legacyMeta.v03HighestTowerFloor` | U02 #8: birebir hedef, gerçek eşdeğerlik R16'da doğrulanır | `EncounterService` | R3.2 / R16 | Koru |
| `encounterFirstClears` | `{[string]: boolean}` | `PlayerStateService` | `profile.dungeon.firstClears` + `legacyMeta.v03EncounterFirstClears` | U02 #8: koru (çift first-clear yok) | `EncounterService` | R3.2 | Koru |
| `recentRewardIds` | `{string}` (cap 32) | `PlayerStateService` | `operations.rewardReceipts` | Kalıcı harita sözleşmesine taşı | `EncounterService`, `WorldBossService` | R3.2 / R3.3 | Koru |
| `recentDuelIds` | `{string}` (cap 32) | `PlayerStateService` | `operations.duelReceipts` | Mode-scoped harita sözleşmesine taşı | `DuelService` | R3.2 / R3.3 | Koru |
| `encounterCooldowns` | `{[string]: number}` | `PlayerStateService` | `legacyMeta.unmappedFields` / Dungeon cooldown adaptörü | Kayıpsız koru | `EncounterService` | R3.2 / R16 | Karantina |
| `duelStats` | `{wins,losses,draws}` | `PlayerStateService` | `profile.duelStats` | Aynen koru (`R1-F01` korundu) | `DuelService`, `SocialService` | R3.2 | `<0/NaN → 0` |
| `arenaStats` | `{arenaWins,arenaLosses,arenaDraws,arenaMatchesPlayed}` | `PlayerStateService` | `profile.arenaStats` | Aynen koru (`R1-F01` korundu) | `DuelService`, `SocialService` | R3.2 | `<0/NaN → 0`, `matches >= w+l+d` |
| `permanentUnlocks` | `{[string]: boolean}` | `PlayerStateService` | `profile.permanentUnlocks` | Aynen koru | `MergeService`, `BuildingService` | R3.2 | Koru |
| `rng.collection` | `{[string]: boolean}` | `RNGService` (RAM) / `ProfileSanitizer` (DS) | `profile.collection` (`{[id]: {stage=1}}`) + `legacyMeta.unknownCollectionIds` | `true → {stage=1}`; bilinmeyenler karantinaya | `RNGService`, `ContentCatalog`, `DuelService` | R3.2 / R8 | `legacyMeta.unknownCollectionIds` (aktif değil) |
| `rng.activeVariant` | `string` (`Standard`/`Economy`/`Military`) | `RNGService` | `profile.activeRaceId` + `profile.legacyEntitlements.keepRaceMigrations` + `legacyMeta.v03ActiveKeepVariant` | U02 #7: `Standard→İnsan`, `Economy→Cüce`, `Military→Ork` (stage 1) | `PlotService`, `ModifierService`, `OfflineCalculator` | R3.2 / R8 | `legacyMeta` içinde ham koru |
| `rng.activeKing` | `string` | `RNGService` | `profile.activeKingId` | Aynen koru | `KingService`, `ModifierService` | R3.2 | Koru |
| `rng.equipped` | `{Weapon, Armor}` | `RNGService` | `profile.equipment` | Aynen koru | `KingService`, `ModifierService` | R3.2 | Koru |
| `rng.shards` | `number` | `RNGService` | `profile.shards` | Tek yetkili Shard bakiyesi (üst kırpma yok) | `RNGService` | R3.2 | `<0/NaN/Inf → 0` |

### 1.3 `activeCivilization` Alanları (`PlayerStateService.buildActiveCivilizationPayload:L120–176`)

| v7 Kaynak Alanı | Veri Tipi | Mevcut Yetkili Sahip | Hedef Schema v8 Alanı | Politika | Runtime Bağımlılıkları | Migrasyon Aşaması | Bilinmeyen Veri Davranışı |
|---|---|---|---|---|---|---|---|
| `worldRunId`, `civilizationRunId` | `string`, `string` | `PlayerStateService` (`activeCivMeta`) | `legacyMeta.v03WorldRunId`, `legacyMeta.v03CivilizationRunId` + kararlı `kingdom.kingdomId` | Yeni kararlı `kingdomId` (Merge'de değişmez); eski ID'ler `legacyMeta` | `WorldSessionService`, `TerritoryService`, `WorldBossService` | R3.2 | Koru |
| `plotId` | `number?` | `PlotService` / `PlayerStateService` | Sunucu oturum ataması (kalıcı değil) | Kalıcı köy yerel koordinat kullanır | `PlotService` | R3.2 / R10 | `legacyMeta` |
| `age` | `1..3` | `PlayerStateService` (`playerAges`) | `kingdom.keepLevel` (`1→1, 2→3, 3→5`) + `profile.legacyEntitlements.ironAccessFromAge3` + `legacyMeta.v03Age` | U02 #1–#2: erişimden kaldır, legacy entitlement koru | `BuildingService`, `SkillService`, `MergeService`, `ResourceService` | R3.2 / R4 | `legacyMeta.v03Age` |
| `resources` (`Wood/Stone/Food/Gold/Iron`) | `{[string]: number}` | `EconomyService` | `kingdom.resources` (yalnız 5 normal kaynak) | Aynen koru (kırpma yok) | `EconomyService`, `TradeService`, `BuildingService` | R3.2 / R5 | Beklenmeyen anahtar karantinaya |
| `resources.IronOre` | `number` | `EconomyService` | `kingdom.resources.Iron` (`ceil(IronOre / 3)`, ek odun kesilmez) + `legacyMeta.v03IronOre` | U02 #3: 3→1 yukarı yuvarla | `ProductionService`, `ResourceService` | R3.2 | `legacyMeta.v03IronOre` |
| `passiveIncome.fractionalGold` | `number` | `PassiveIncomeService` | `kingdom.offlineSnapshot` / runtime carry | Kayıpsız koru | `PassiveIncomeService` | R3.2 / R5 | `legacyMeta` |
| `buildings` | `{definitionId, buildingVariantId, gx, gz, level}[]` | `BuildingService` | `kingdom.buildings` (kararlı `buildingId` + yerel `gx, gz`) + `IronSmelter` → `legacyMeta.v03Smelters` + korumalı iade | U02 #4: `IronSmelter` kaldırılır, doğrulanabilir maliyet iade edilir | `BuildingService`, `PlotService` | R3.2 / R6–R7 | `legacyMeta.v03Smelters` |
| `camps`, `defenses` | `{id, definitionId, buildingVariantId, level, regionId, x, z, anchorNx, anchorNz, active?, pendingPlacement}[]` | `BuildingService` | Dış dünya sunucuya özeldir; eski kayıtlar `legacyMeta.unmappedFields` içinde korunur | V0.5'te kalıcı köy dış dünya koordinatı taşımaz | `BuildingService`, `CombatService` | R3.2 / R11 | Karantina (otomatik silinmez) |
| `civilizationSkills` | `{[skillId]: number}` | `SkillService` | `kingdom.skillTree` + kaldırılan `SmeltingEfficiency`/`SmelterCapacity` → `legacyMeta.v03RemovedSkills` + korumalı iade | U02 #6: doğrulanabilir maliyet iadesi; diğer skill'ler korunur | `SkillService`, `ModifierService` | R3.2 / R4 | `legacyMeta.v03RemovedSkills` |
| `productionJobs` | `{buildingId, recipeId, jobId, state, remainingDuration, totalDuration, paused, inputsConsumed, outputPending, pendingOutputs, autoRepeat, completedCount, jobSeq, lastDeliveredJobId, lastDeliveredJobSeq}[]` | `ProductionService` | `legacyMeta.v03PendingOutputs` + tek seferlik korumalı teslimat (`pendingRewards` / `rewardReceipts`) | U02 #5: tüketilmiş girdili iş ve `OutputPending` yalnızca 1 kez teslim; önceden teslim edilenler tekrar verilmez | `ProductionService` | R3.2 | `legacyMeta.v03PendingOutputs` |
| `workers` | `{workerVariantId, assignedResourceType, assignedRegionId, assignedCampId, targetResourceId}[]` | `UnitService` | `kingdom.workers` + `kingdom.assignmentTemplates` | Fiziksel işçi ve görev şablonu ayrılır; dış hedef çözümsüzse `SuspendedExternal` | `UnitService`, `OfflineCalculator` | R3.2 / R7 | Koru |
| `combat` (`campConquered`, `soldiers[]`) | `{campConquered: boolean, soldiers: {id, unitType, soldierVariantId, squadId, assignedGuardCampId, autoEnabled}[]}` | `CombatService` (`SoldierCombat`) | `kingdom.soldiers` + `kingdom.armyGroups` + `kingdom.assignmentTemplates` | Fiziksel asker, grup ve şablon ayrılır | `CombatService` | R3.2 / R12 | Koru |
| `worldBonuses`, `lastSavedAt`, `lastOfflineRewardedAt`, `lastOfflineCivRunId` | `table`, `number`, `number`, `string?` | `PlayerStateService` | `kingdom.lastAccountedAt` + `kingdom.offlineSnapshot` + `legacyMeta` | Aynı çevrimdışı periyot çift ödüllendirilmez | `OfflineCalculator` | R3.2 / R5 | Karantina |

*Çalışma zamanı (kalıcı olmayan) servisler:* `TerritoryService` (bölge sahipliği), `WorldBossService` (boss spawn/katkı), `DuelService` (aktif arena koşuları), `EncounterService` (aktif zindan/kule koşuları) kendi kalıcı DataStore tablolarını yazmaz; kalıcı çıktıları (`duelStats`, `arenaStats`, `highestTowerFloor`, `encounterFirstClears`, `recentRewardIds`, `recentDuelIds`) `PlayerStateService` üzerinden tek atomik kayda işlenir.

---

## 2. Schema v8 Dört Bölümlü Atomik Kayıt Sözleşmesi (`SchemaV8.luau`)

### 2.1 `profile`
- `mergeCount`, `kingLevel`, `kingXP`, `collection: { [itemId]: { stage: 1..4 } }` (edinilmemiş öğeler yazılmaz; başlangıç listesi `SchemaV8` içinde sabit kodlanmaz — `Config.RNG.GetStarterCollection()` tek kaynaktır).
- `activeRaceId`, `activeKingId`, `equipment`, `shards` (tek yetkili Shard bakiyesi).
- `pity: { goldWheel, royalWheel }` (iki bağımsız sayaç).
- `royalSpinEntitlements: { freeDaily, earned, paid, lastDailyGrantKey }`.
- `dungeon: { highestFloor, firstClears, bestTimes }`.
- `achievements`, `claimedCollectionSets`, `duelStats`, `arenaStats`, `daily`, `rankingCounters`, `permanentUnlocks`.
- `legacyEntitlements: { ironAccessFromAge3, keepRaceMigrations, battleTowerLegacyMapping }`.

### 2.2 `kingdom`
- `kingdomId` (Merge'de değişmez; `NormalizeRecord` gizli rastgele ID üretmez), `generation` (`>= 1` pozitif tam sayı, eski komut/işlemleri geçersiz kılar; sunucu `serverWorldRunId`'den ayrıdır).
- `keepLevel`, `plotSize`, `buildings` (kararlı `buildingId`, `definitionId`, yerel `gx, gz`, `level`, `variantId`, opsiyonel `constructionJobId` — dünya koordinatı kullanılmaz), `wall`, `skillTree`.
- `resources: { Wood, Stone, Food, Gold, Iron }` (**yalnız 5 normal kaynak**; `IronOre` ve `Shard` bu tabloda yasaktır).
- `workers`, `soldiers` (`autoEnabled` boolean korunur — R3.2-F02), `assignmentTemplates` (`Active | SuspendedExternal | Unresolved`, `targetResourceId` ve `autoEnabled` korunur, fiziksel NPC olmadan da saklanır), `armyGroups`.
- `constructionJobs`, `trainingJobs` (`jobId`, `jobType`, hedef kimliği, zamanlama, `paidCost`, `status`, `completionId`).
- `monuments`, `buffInventory`, `activeBuffs` (`remainingOnlineSeconds` — çevrimdışı duvar saati süreyi kendiliğinden azaltmaz).
- `offlineSnapshot`, `lastAccountedAt`, `pendingRewards: { normal, paid }`, `marketQuota`, `mergeProtectionUntil`.

### 2.3 `operations`
- `sessionFence: { sessionId, sessionLockExpiresAt, serverWorldRunId, fenceGeneration }` (180sn DataStore oturum kilidi; 300sn yerel rejoin rezervinden ayrıdır — bkz. `docs/v0.5/SESSION_FENCING_AND_REJOIN_SPEC.md`).
- `saveRevision`, `recentTransitions`.
- `rewardReceipts`, `duelReceipts`, `purchaseReceipts`: kısa FIFO listesiyle silinmeyen, `operationId` / `mode:runId` / `receiptId` anahtarlı kalıcı harita sözleşmesi (`operationId`, `kind`, `status`, `fingerprint`, `committedAt`, `revision`, `epoch`).
- `pendingIntents` *(R3.3)*: `{ [operationId]: { operationId, operationKind, source, createdAt, fingerprint, epoch?, immutableOutcome } }` — commit öncesi dayanıklı kurtarma niyeti defteri (`DurableSettlement.CommitIntent` / `RecoverPendingIntents`).
- `lastSaveOperationId` *(R3.3.1)*: opsiyonel `string?` — son başarılı `CoordinateSaveSnapshot` (`SavePlayer`/`ExitSave`) işlem kimliği (`ReconcileOperation` doğrulaması için).
- `receiptRetention` *(R3.3)*: `{ rewardReceiptCap = 200, duelReceiptCap = 200, purchaseReceiptCap = 500, archivedRewardEpoch = 0, archivedDuelEpoch = 0, archivedCounts = { reward = 0, duel = 0, purchase = 0 } }` — güvenli kapasite blokajı (R3.3.1'de `CompactReceipts` devre dışı; detay: `docs/v0.5/DURABLE_SETTLEMENT_SPECIFICATION.md`).

### 2.4 `legacyMeta` / Karantina
- `migrationSourceVersion`, `migrationPolicyVersion`, `migratedAt`, `v03Age`, `v03IronOre`, `v03Smelters`, `v03PendingOutputs`, `v03KeepVariants`, `v03ActiveKeepVariant`, `v03HighestTowerFloor`, `v03EncounterFirstClears`, `v03RemovedSkills`, `v03WorldRunId`, `v03CivilizationRunId`.
- `unknownCollectionIds`: bilinmeyen veya bozuk çağlı koleksiyon girdileri aktif oyun hakkına dönüşmeden korunur.
- `unmappedFields`: ham bilinmeyen üst-düzey ve alt-bölüm alanları **kayıplı sanitizasyon öncesinde** saklanır.
- `quarantineReport`: `{ preservedFieldCount, unknownCollectionCount, estimatedBytes, truncated, softByteLimit = 65536 }` (64 KiB yumuşak sınır; sınırsız ham kopyalama önlenir).

---

## 3. R3.1-C — Bekleyen Ödül Sözleşmesi (`kingdom.pendingRewards`)

Her bekleyen ödül kaydı:
`{ rewardId, source, rewardType, category, protected, mergePolicy, items, remaining, partialDelivery, operationId, createdAt, expiresAt = nil }`

| Kategori | Kanal | Normal 50 Kotasına Dahil mi? | Süre Aşımı (`expiresAt`) | Merge Politikası | Silinme Koruması |
|---|---|---|---|---|---|
| `NormalResource` | `normal` | Evet (maks `50`) | Yok (`nil`) | `ResetOnMerge` (karışık ise `SplitOnMerge`) | Kota dolunca eski ödül silinmez |
| `ShardOrCollection` | `normal` | Evet (maks `50`) | Yok (`nil`) | `PreserveOnMerge` | Kota dolunca eski ödül silinmez |
| `ProtectedMigrationCompensation` | `normal` | **Hayır (50 normal kotasından muaf)** | Yok (`nil`) | `PreserveOnMerge` | Tahliyeden ve 50 kotasından muaf (`exemptFromEviction = true`) |
| `PaidEntitlement` | `paid` | **Hayır (ayrı kanal)** | Yok (`nil`) | `PreserveOnMerge` | Asla normal kotadan etkilenmez veya düşmez |

- **Kısmi Teslimat & `deliveryState` (`R3.1-F04`):** `rewardId` kısmi teslimatta değişmez ve hem `normal` hem `paid` kanalları boyunca tekildir (`DUPLICATE_REWARD_ID`). `remaining`, `items` içinde tanımlı olmayan hiçbir kaynak/shard/koleksiyon/hak içeremez (`REMAINING_UNDECLARED_GRANT`); `0 <= remaining <= items` ve açık `deliveryState` (`Unclaimed | PartiallyDelivered | FullyDelivered`) tutarlılığı `ValidateRecord` ile doğrulanır.
- **Fail-Closed Güvenlik Garantileri (`R3.1-F01`–`F03`):** Karantina boyut aşımı (`QuarantineLimitExceeded`), çakışan karantina anahtarı (`QuarantineKeyCollision`), önceden kesilmiş kayıt (`QuarantinePreviouslyTruncated`), eksik zorunlu bölüm/kritik alan (`MissingMandatorySection` / `MissingCriticalField`) ve iç içe alt tablolardaki bilinmeyen anahtarlar fail-closed ve kayıpsız olarak yönetilir; eski koordinatsız binalar sahte koordinat üretilmeden `pendingPlacement = true` olarak korunur.
- **Karışık Ödüller (`SplitOnMerge`):** Aynı ödülde hem normal kaynak (`items.resources`) hem korumalı Shard/koleksiyon (`items.shards` / `collectionIds` / `entitlements`) varsa `ClassifyPendingReward` `mergePolicy = "SplitOnMerge"` döner; Merge yalnızca `normalResetKeys = { "resources" }` kısmını sıfırlayabilir, `protectedPreserveKeys` aynı `rewardId` ile korunur.

---

## 4. R3.1-E — Veri Sahipliği ve Bağımlılık Sözleşmesi (Mevcut R3.0 vs Hedef V0.5)

R3.1'de mevcut çalışma zamanı sahipliği **değiştirilmez**; hedef tek-yetkili sahiplik planı aşağıdaki gibidir (birden fazla servisin aynı ekonomik bakiyeyi bağımsız kopyalarla değiştirmesi yasaktır):

| Veri Alanı | Mevcut Yetkili Sahip (R3.0 / v7) | Hedef Tek Yetkili Sahip (V0.5 / v8) | Kalıcı Konum |
|---|---|---|---|
| Normal Kaynak Bakiyesi (`W/S/F/G/Iron`) | `EconomyService` (RAM) → `PlayerStateService` (DS) | `EconomyService` tek ledger API → `PlayerStateService` (DS) | `kingdom.resources` |
| Shard Bakiyesi | `RNGService` (RAM) → `PlayerStateService` (DS) | `RNGService` (veya R5/R8 sonrası ortak cüzdan portu; tek sahip) → `PlayerStateService` | `profile.shards` |
| Koleksiyon Sahipliği (`itemId → stage`) | `RNGService` (RAM) + `ContentCatalog.GetStarterCollection` | `RNGService` + `ContentCatalog` (tek kanonik starter) → `PlayerStateService` | `profile.collection` |
| Kral İlerlemesi (`kingLevel`, `kingXP`, `activeKingId`, `equipment`) | `PlayerStateService` (XP/Lv) + `RNGService` (Kral/Ekipman) | `PlayerStateService` (XP/Lv) + `RNGService` (seçim) → `ModifierService` salt-okunur okur | `profile.*` |
| Bina Kayıtları (yerel koordinat & seviye) | `BuildingService` | `BuildingService` (yerel grid `PlotService` üzerinden) → `PlayerStateService` | `kingdom.buildings` |
| Fiziksel NPC Varlıkları (`workers`, `soldiers`) | `UnitService` + `CombatService` (`SoldierCombat`) | `UnitService` (işçiler) + `CombatService` (askerler) — geçici fiziksel ID | `kingdom.workers`, `kingdom.soldiers` |
| NPC Görev Şablonları (`assignmentTemplates`) | Yok (işçi/asker kaydına gömülü) | `UnitService` / `CombatService` (kalıcı şablon, fiziksel NPC'den ayrı) | `kingdom.assignmentTemplates` |
| İnşaat & Eğitim İşleri | Yok (`task.delay` geçici) | `BuildingService` (`constructionJobs`) + `UnitService`/`CombatService` (`trainingJobs`) | `kingdom.constructionJobs`, `kingdom.trainingJobs` |
| Buff Envanteri & Aktif Bufflar | Yok | Ekonomi/Buff alt modülü (R17) → `ModifierService` salt-okunur okur | `kingdom.buffInventory`, `kingdom.activeBuffs` |
| Bekleyen Ödül Teslim Hakları | RAM-only (`EncounterService` / `WorldBossService`) | `PlayerStateService` + `DurableSettlement` (R3.3) + `EconomyService` teslimat portu | `kingdom.pendingRewards` |
| İşlem Defteri (`sessionFence`, receipts) | `PlayerStateService` + `SessionLockStore` | `PlayerStateService` + `SessionLockStore` + `DurableSettlement` (R3.3–R3.4) | `operations.*` |

---

## 5. R3.1-F — Aktif v7 İzolasyonu ve Kayıt Boyutu Ölçümleri

- **İzolasyon Kapısı:** `SchemaMigrations.SCHEMA_VERSION = 7` aktiftir. `src/` içinde hiçbir çalışma zamanı dosyası `SchemaV8.luau`'yu `require` etmez. v7 `SchemaMigrations.MigrateSave` bir v8 kaydını (`v8 > v7`) reddeder ve üzerine yazmaz; `SchemaV8.NormalizeRecord` bir v7 kaydını reddederek R3.2 migrasyon motorunu zorunlu kılar.
- **Ölçülen JSON-Eşdeğeri Boyutlar (`tests/offline/schema_v8_contract_tests.luau`, deterministik tahmin):**
  - Varsayılan yeni oyuncu (14 başlangıç koleksiyonu): **`2.341 B`** (`profile=1.091 B`, `kingdom=694 B`, `operations=197 B`, `legacyMeta=290 B`)
  - Orta ilerleme (`12` bina, `10` işçi, `10` şablon, `8` asker, `10` receipt): **`7.672 B`** (`~7.5 KiB`)
  - Yoğun / karantina (`50` normal pending + `6` paid pending + `50` receipt + `2 KiB` karantina): **`29.394 B`** (`~28.7 KiB`; uyarı eşiği `256 KiB`, Roblox DataStore tavanı `4 MiB`).
- **Aktivasyon Ön Koşulu:** Schema v8 ancak R3.2 (`v1..v7 → v8` deterministik migrasyon), R3.3 (`DurableSettlement` / `F05`) ve R3.4 (`SessionFence` + kabul paketi) kapıları geçildikten ve kullanıcı onayladıktan sonra etkinleştirilebilir.
