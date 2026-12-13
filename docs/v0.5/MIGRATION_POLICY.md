# Idle Kingdoms V0.5 — Onaylanan Migrasyon, Merge ve Bekleyen Ödül Politikası (`MIGRATION_POLICY.md`)

**Tarih:** 2026-12-13 · **Politika Sürümü:** `V0.5-R3.1-U02-U03-U05`  
**Durum:** 13 kararın tamamı kullanıcı tarafından onaylanmıştır. **R3.1.1 güvenlik kapanışı (`R3.1-F01..F04`)** ve **R3.2 deterministik `v1..v7 → v8` migrasyon motoru** ([SchemaV8Migration.luau](../../src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau), [migrate_v8_dryrun.luau](../../tools/migrate_v8_dryrun.luau), [schema_v8_migration_tests.luau](../../tests/offline/schema_v8_migration_tests.luau)) offline düzeyde tamamlanmıştır. **Aktif çalışma zamanı şeması hâlâ `SCHEMA_VERSION = 7`'dir.**

> **Düzeltme Notu:** R3.0 raporundaki `U02/U03/U05` etiket karışıklığı ve hatalı Keep varyant isimleri (`StoneKeep`/`RoyalCastle`) düzeltilmiştir. Gerçek V0.3 `ContentCatalog.KEEP_VARIANTS` kimlikleri **`Standard`**, **`Economy`** ve **`Military`** şeklindedir.

---

## 1. Onaylanan 13 Politika Kararı

### U02 — Eski Kayıt Dönüşümü (8 Karar)

| # | Politika | Onay Durumu |
|---|---|---|
| **1** | Eski `Age 1 → Kale Lv.1`, `Age 2 → Kale Lv.3`, `Age 3 → Kale Lv.5` olarak dönüştürülür. | **Onaylandı (O)** |
| **2** | Eski `Age 3` oyuncularının kazanılmış Demir erişimi kalıcı `legacyEntitlements.ironAccessFromAge3 = true` olarak korunur; `mergeCount` artırılmaz. | **Onaylandı (O)** |
| **3** | `IronOre`, **`3 cevher → 1 Demir`** oranıyla dönüştürülür (`math.ceil(totalIronOre / 3)`). Kalan yukarı yuvarlanır; ek Odun bedeli kesilmez. | **Onaylandı (O)** |
| **4** | `IronSmelter` binaları kaldırılır; doğrulanabilir yatırım maliyeti tamamen iade edilir (`Config.BUILDINGS.IronSmelter.cost`: bina başına `120 Wood + 100 Stone + 50 Gold`). | **Onaylandı (O)** |
| **5** | Girdileri tüketilmiş (`inputsConsumed == true`) üretim döngülerine karşılık kazanılmış tarif çıktısı yalnızca bir kez teslim edilir. `OutputPending` kaybolmaz. `lastDeliveredJobId`/`lastDeliveredJobSeq` ile daha önce teslim edilmiş çıktılar yeniden verilmez. | **Onaylandı (O)** |
| **6** | Kaldırılan `SmeltingEfficiency` ve `SmelterCapacity` yeteneklerinin doğrulanabilir kümülatif yatırım maliyetleri (`SkillService.GetCost(skillId, 1..level)`) tamamen iade edilir. | **Onaylandı (O)** |
| **7** | Eski Keep varyant eşlemesi: **`Standard → İnsan`**, **`Economy → Cüce`**, **`Military → Ork`**; başlangıç koleksiyon çağı **`1`**. Eski sahiplik ve aktif seçim bilgileri korunur (kesin ırk katalog ID/statları R8'de tanımlanır; geçici migrasyon hakları uygulanmış ırk mekaniği sayılmaz). | **Onaylandı (O)** |
| **8** | Eski `BattleTower` için birebir kat eşlemesi hedeflenir (`v03HighestTowerFloor` ve `v03EncounterFirstClears` korunur). Gerçek eşdeğerlik **R16**'da doğrulanır (`equivalenceVerifiedInR16 = false`). Eski first-clear ve teslim kimlikleri korunur (çift ödül yok). | **Onaylandı (O)** |

### U03 — Merge Davranışı (4 Karar)

| # | Politika | Onay Durumu |
|---|---|---|
| **9** | Bekleyen **normal kaynak ödülleri** Merge sırasında sıfırlanır. **Shard, koleksiyonlar, ücretli teslim hakları (`PaidEntitlement`) ve korumalı migrasyon tazminatları (`ProtectedMigrationCompensation`)** Merge sırasında korunur. Karışık ödüllerde (`SplitOnMerge`) yalnızca normal kaynak kısmı sıfırlanır, aynı kayıttaki korumalı Shard/koleksiyon korunur. | **Onaylandı (O)** |
| **10** | İksir envanteri (`buffInventory`) ve aktif iksirlerin kalan çevrimiçi süreleri (`activeBuffs[].remainingOnlineSeconds`) Merge sırasında korunur. | **Onaylandı (O)** |
| **11** | Merge sırasında NPC eğitim kuyruğu (`trainingJobs`) sıfırlanır ve ödenmiş eğitim bedelleri iade edilmez. İnşaat kuyruğu (`constructionJobs`) korunur. | **Onaylandı (O)** |
| **12** | Merge sonrası NPC görev doldurma önceliği: **`Gıda → Odun → Taş → Demir → Diğer kayıtlı görevler`** (`SchemaV8.REFILL_PRIORITY`). Kayıtlı olmayan yeni görevler kendiliğinden oluşturulmaz. | **Onaylandı (O)** |

### U05 — Bekleyen Ödül Sistemi (1 Karar)

| # | Politika | Onay Durumu |
|---|---|---|
| **13** | Normal özel ödüller için **`50` kayıtlık kota**, **süre aşımı olmaması (`expiresAt = nil`)** ve **güvenli kısmi teslim** (kararlı `rewardId` değişmeden `remaining` azalması) onaylanmıştır. Ücretli teslim hakları (`pendingRewards.paid`) normal 50 kotasından tamamen ayrıdır; kazanılmış ücretli haklar asla kaybolmaz veya tahliye edilmez. | **Onaylandı (O)** |

---

## 2. Onaylanan Davranışlar vs Henüz Açık Sayısal Denge Parametreleri

| Onaylanan Davranışsal Politika (Kilitli) | Henüz Belirlenmemiş Sayısal / Tasarım Parametreleri (Açık — Varsayım Yapılmaz) |
|---|---|
| `U02 #1–#8` dönüşüm, iade ve koruma kuralları | `U01`: M0–M3 Kale tavanları ve Merge Altın bedelleri (R4) |
| `U03 #9–#12` Merge reset/koruma ve görev önceliği | `U04`: Her kaynak ve Shard depo kapasitesi eğrisi (R5) |
| `U05 #13` 50 normal kota, süresiz, kısmi teslim, ayrı paid kanal | `U09`: Irk nihai katalog ID'leri, statları, Mythic uzmanlıklar ve çağ yükseltme fiyatları (R8) |
| Karantinadaki bilinmeyen alanların kayıpsız saklanması | `U16`–`U27`: Raid, Kral/GS, Hisar, Boss, Dungeon (R16), Çark, Pazar, İksir ve Premium sayısal tabloları |

---

## 3. R3.2 Gerçek Alan Eşleme Tablosu (`v1..v7 → v8` Planı — R3.2'de Kodlanacak)

| v7 Kaynak | R3.2 Dönüşüm Kuralı | v8 Hedef |
|---|---|---|
| `activeCivilization.age` (`1\|2\|3`) | `1→1`, `2→3`, `3→5`; eğer `age == 3` ise `ironAccessFromAge3 = true`, `mergeCount` değişmez | `kingdom.keepLevel`, `profile.legacyEntitlements.ironAccessFromAge3`, `legacyMeta.v03Age` |
| `activeCivilization.resources.IronOre` | `bonusIron = math.ceil(ironOre / 3)` (`0` ise `0`), ek Odun kesilmez | `kingdom.resources.Iron += bonusIron`, `legacyMeta.v03IronOre = ironOre` |
| `activeCivilization.buildings` (`definitionId == "IronSmelter"`) | Kaldır; her tesis için `120W + 100S + 50G` doğrulanabilir tazminat (`ProtectedMigrationCompensation`) + ham kayıt `legacyMeta.v03Smelters` | `kingdom.pendingRewards.normal` (korumalı tazminat) veya doğrudan cüzdan (R3.2 manifestosu), `legacyMeta.v03Smelters` |
| `activeCivilization.productionJobs` | `outputPending == true` veya `inputsConsumed == true` olan ve `jobId ~= lastDeliveredJobId` işlerin tarif çıktısı (`SmeltIron → 1 Iron`) tek seferlik korumalı teslimat (`operationId = "MigV8_Prod_" .. jobId`) | `kingdom.pendingRewards.normal` (`ProtectedMigrationCompensation`), `operations.rewardReceipts`, `legacyMeta.v03PendingOutputs` |
| `activeCivilization.civilizationSkills.SmeltingEfficiency` (`lv = 1..5`) | Kümülatif maliyet `sum_{k=1..lv} { Stone=50*k, Iron=5*k, Gold=40*k }` iade | Korumalı migrasyon tazminatı + `legacyMeta.v03RemovedSkills.SmeltingEfficiency = lv` |
| `activeCivilization.civilizationSkills.SmelterCapacity` (`lv = 1..2`) | Kümülatif maliyet `sum_{k=1..lv} { Wood=100*k, Stone=100*k, Iron=10*k }` iade | Korumalı migrasyon tazminatı + `legacyMeta.v03RemovedSkills.SmelterCapacity = lv` |
| `persistentProfile.rng.collection` (`Standard`/`Economy`/`Military`) | `Standard→Human`, `Economy→Dwarf`, `Military→Orc` (`initialStage = 1`, `owned`, `wasActive`) | `profile.legacyEntitlements.keepRaceMigrations`, `profile.activeRaceId`, `legacyMeta.v03KeepVariants`, `legacyMeta.v03ActiveKeepVariant` |
| `persistentProfile.rng.collection` (diğer öğeler) | Bilinenler `{ stage = 1 }`; bilinmeyenler `legacyMeta.unknownCollectionIds` | `profile.collection`, `legacyMeta.unknownCollectionIds` |
| `persistentProfile.highestTowerFloor`, `encounterFirstClears` | Birebir kopyala; `equivalenceVerifiedInR16 = false` | `profile.dungeon.highestFloor`, `profile.dungeon.firstClears`, `profile.legacyEntitlements.battleTowerLegacyMapping`, `legacyMeta.*` |
| `persistentProfile.duelStats`, `arenaStats`, `recentDuelIds`, `recentRewardIds` | Eksiksiz koru; dedup kimliklerini `operations.duelReceipts` ve `operations.rewardReceipts` haritalarına dönüştür | `profile.duelStats`, `profile.arenaStats`, `operations.duelReceipts`, `operations.rewardReceipts` |
| `activeCivilization.workers`, `combat.soldiers` | Fiziksel NPC kaydı + kararlı `assignmentTemplates` (dış bölge hedefleri `SuspendedExternal`) | `kingdom.workers`, `kingdom.soldiers`, `kingdom.assignmentTemplates`, `kingdom.armyGroups` |
| `activeCivilization.civilizationRunId` / `worldRunId` | Kararlı `kingdomId` yalnız eksikse deterministik üret; eski ID'leri `legacyMeta`'ya yaz | `kingdom.kingdomId`, `legacyMeta.v03CivilizationRunId`, `legacyMeta.v03WorldRunId` |

---

## 4. R3.2 Dönüşüm Manifestosu Sözleşmesi (Dry-Run & Audit Çıktısı)

R3.2 migrasyon motoru her dönüştürülen fixture/kayıt için aşağıdaki salt-okunur manifestoyu üretecektir:
- `sourceVersion` (`1..7`), `targetVersion` (`8`), `policyVersion` (`"V0.5-R3.1-U02-U03-U05"`).
- `inputChecksum` / `outputChecksum` (deterministik kanonik özet).
- `transformations`: `{ ageToKeep, ironOreToIron, smeltersRefunded, productionOutputsGranted, skillsRefunded, keepToRaceMapped, towerMapped }`.
- `quarantineSummary`: `{ preservedFieldCount, unknownCollectionCount, estimatedBytes, truncated }`.
- `unaccountedLossCount`: **zorunlu olarak `0`** (sıfır sessiz veri kaybı).

---

## 5. R3.2 Uygulanan Migrasyon Test Matrisi & R3.3 Bağımlılıkları

- **Offline Dry-Run (`lune run tools/migrate_v8_dryrun.luau`):** `total=13`, `migrated_ok=10` (tüm v1–v7 geçerli fixture'larda özyinelemeli yaprak muhasebesiyle `unaccountedLossCount = 0`, `idem = PASS`), `expected_rejected=3` (`corrupt_non_table`, `v7_corrupt_and_missing_fields`, `v99_unsupported_future`), `unexpected_failures=0`.
- **Offline Migrasyon Test Paketi (`lune run tests/offline/schema_v8_migration_tests.luau`):** `137/137 PASS` — R3.2.1 (`R3.2-F01..F04`) dahil: özyinelemeli yaprak muhasebesi, kaçışlı çakışmasız yollar, `autoEnabled`/`targetResourceId` korunumu, seyrek dizi & geçersiz tanım reddi, geçerli `ProfileOnlyV7` vs eksik/bozuk v7 ayrımı, bilinmeyen/belirsiz üretim işi blokajı, gerçek `SkillService.GetCost` çapraz doğrulaması ve checksum yeniden hesaplansa bile sahte hedef değerleri yakalayan bağımsız `ValidateMigrationResult` (`ComputeCanonicalChecksum` kriptografik garanti değil, deterministik eşitlik parmak izidir).
- **R3.3 Ödül & Makbuz Defteri Bağımlılıkları (`F05` için):**
  1. Tek oyuncu mutasyon sıralayıcısı (`SavePlayer` / `CommitTransition` / `CommitDurableReward` / `CommitArenaResult` / `CommitPurchaseReceipt`).
  2. `operations.rewardReceipts` / `duelReceipts` / `purchaseReceipts` büyüme bütçesi, arşivleme/sıkıştırma ve `UpdateAsync` atomik yazım sınırları.
  3. `pendingRewards.normal` (50 kota) + `ProtectedMigrationCompensation` (kotadan muaf) + `pendingRewards.paid` için dayanıklı kısmi teslim & yer ayırma motoru.
  4. Eski v7 bounded ring'den aktarılan `historicalBoundedRingOnly = true` makbuzların sınırlı kapsamının korunması (tüm tarihsel işlemlerin bilindiği varsayılmaz).
