# Idle Kingdoms V0.5 — R4 Kale İlerlemesi ve Kalıcı Krallık Merge Sözleşmesi

**Durum:** `OfflineVerified` · `RuntimeVerificationPending` · `ProductionActivationBlocked`  
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması hâlâ **v7**)  
**Konfigürasyon Sürümü:** `V0.5-R4-PROVISIONAL-U01` (`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`)

---

## 1. Mimari ve İzolasyon Sınırı

R4 kapsamında oluşturulan dört modül tamamen saf, bağımsız (`0` `require`, `0` doğrudan `DataStoreService`/`MarketplaceService` bağlaması) ve aktif v7 runtime servislerinden izole olarak tasarlanmıştır:

| Modül | Rol | Aktif v7 Etkisi |
|---|---|---|
| `src/ReplicatedStorage/Shared/ProgressionConfigV05.luau` | Merkezi versiyonlanabilir geçici U01 yapılandırması, M0–M3 katmanları, Kale Lv.1–20 tablosu, Age'siz `CONTENT_ACCESS`, eski v7 Age bağımlılık haritası | Yok (izole) |
| `src/ServerScriptService/Services/Progression/ProgressionResolver.luau` | Ortak erişim, kapasite, Kale tavanı, bina/sur `<= keepLevel`, Kale değiştirilemezliği ve R6-hazır Kale yükseltme iş sözleşmesi | Yok (izole) |
| `src/ServerScriptService/Services/Progression/KingdomMergeService.luau` | Atomik Kale yükseltme rezervasyon/tamamlama, kalıcı krallık kısmi-sıfırlamalı Merge (`UpdateAsync` + R3 fencing/coordinator), U03 #12 şablon doldurma, dış dünya sahiplik adaptörü, 600sn Merge koruması, HUD snapshot | Yok (izole) |
| `src/StarterPlayer/StarterPlayerScripts/HUD/ProgressionV05PanelHelper.luau` | Sunucu-yetkili snapshot'tan saf istemci biçimlendirme yardımcıları (`0` RemoteEvent, `0` döngü) | Yok (izole) |

---

## 2. Görev A — Eski Age Bağımlılıklarının Ayrımı

Mevcut v7 kod tabanında **24 kaynak dosyasında** eski `minAge` / `GetAge` / `AdvanceAge` / `TryAdvanceAge` / `requiredAge` bağımlılığı tespit edilmiştir (`Config.luau`, `StudioTestSuite.luau`, `DuelService.luau`, `TradeService.luau`, `Bootstrap.server.luau`, `BuildingService.luau`, `EncounterService.luau`, `PlayerStateService.luau`, `MergeService.luau`, `ProductionService.luau`, `RNGService.luau`, `SkillService.luau`, `TopBarModule.luau` vb.).

| Eski V0.3/v7 Sistemi | Eski Otorite | V0.5 Hedef Otoritesi | v7 Uyumluluk Durumu |
|---|---|---|---|
| `PlayerStateService.TryAdvanceAge / GetAge` | Medeniyet Age 1..3 | `kingdom.keepLevel` + `profile.mergeCount` | Aktif v7'de korundu; R4 v8 akışında tamamen yok sayılır |
| `BuildingService` / `Config.BUILDINGS.minAge` | Bina Age kilidi | `ProgressionResolver.EvaluateAccess` (Merge + Keep) | Aktif v7'de korundu |
| `MergeService.evaluateTier` (`req.minAge`) | Merge için Age 2/3 | `KingdomMergeService.BuildMergePreview` (`keepLevel >= keepLevelCap`) | Aktif v7'de korundu |
| `ResourceService` / `TradeService` / `ProductionService` | Age 3 `IronOre` & `IronSmelter` | Merge 1 Demir **veya** `legacyEntitlements.ironAccessFromAge3` (`U02 #2`) | Aktif v7'de korundu |
| `SkillService` / `RNGService` / `EncounterService` / `DuelService` | Age bazlı erişim | `ProgressionResolver.EvaluateAccess`; Koleksiyon Stage 1–4 Age'den bağımsız | Aktif v7'de korundu |

`ProgressionResolver` kaynak girdideki `age`, `v03Age`, `minAge`, `forgedUnlock` alanlarını kesinlikle okumaz.

---

## 3. Görev B & C — İlerleme, Kapasite ve Kale Kuralları

- **Sınıf Açılım Sırası (Merge 0–3, Merge 4 YOK):**
  - `M0`: Piyade (`Infantry`)
  - `M1`: Süvari (`Cavalry`) + Demir (`Iron`)
  - `M2`: Okçu (`Archer`)
  - `M3`: Büyücü (`Mage`)
- **Legacy Demir Hakkı (`U02 #2`):** `profile.legacyEntitlements.ironAccessFromAge3 == true` ise `M0` düzeyinde Demir erişimi `mergeCount` artırılmadan sağlanır.
- **Kale Değişmezleri:**
  - `keepLevel <= GetKeepLevelCap(mergeCount)`.
  - Tüm bina ve sur seviyeleri `<= keepLevel` (`ValidateBuildingLevelAgainstKeep`).
  - Kale yıkılamaz, taşınamaz veya kaybedilemez (`ValidateKeepImmutability`).
  - Kale seviyesi Merge sırasında sıfırlanmaz.
- **R6-Hazır Kale Yükseltme Sözleşmesi:**
  - `StartKeepUpgrade`: Tek atomik `UpdateAsync` içinde R3.4 fence + `rewardReceipts[operationId]` dedup + maliyet kesintisi + `constructionJobs` kaydı.
  - `CompleteKeepUpgradeJob`: Mevcut işi atomik tamamlar, `kingdom.keepLevel` ve `Keep` bina seviyesini günceller, mükerrer/tavan üstü tamamlamayı reddeder.

---

## 4. U01 Geçici Denge Karar Tablosu (ONAYLANMAMIŞ — ÜRETİMDE KAPALI)

> **UYARI:** Aşağıdaki sayısal değerler yalnızca R4 geliştirme ve offline doğrulama içindir (`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`). Kullanıcı onayı olmadan üretim dengesi kabul edilemez.

| Merge Katmanı | Önerilen Kale Tavanı | Merge İçin Gerekli Kale | Önerilen Altın Bedeli (U01) | Açılan Sınıf / Kaynak | Önerilen İnşaat Slotu | Önerilen Maks. Plot |
|---:|---:|---:|---:|---|---:|---:|
| **Merge 0** | Lv.5 | — | — | Piyade (Gıda/Odun/Taş/Altın) | 1 | 14 |
| **Merge 1** | Lv.10 | Lv.5 | 10.000 Altın | Süvari + Demir | 2 | 16 |
| **Merge 2** | Lv.15 | Lv.10 | 25.000 Altın | Okçu | 2 | 18 |
| **Merge 3** | Lv.20 | Lv.15 | 60.000 Altın | Büyücü (Maks. Merge; Merge 4 yok) | 3 | 20 |

- **Kale Seviyesi Getirileri (Lv.1–20, Geçici U01):** `buildingCountCapBase = 6 + 2*lv`, `territoryCapBase = 1 + floor(lv/4)`, `specialBuildingCapBase = floor(lv/5)`, `maxBuildingLevel = lv`, `maxWallLevel = lv`, `plotMaxSize` (Lv.1–4: 12, Lv.5–9: 14, Lv.10–14: 16, Lv.15–19: 18, Lv.20: 20).

---

## 5. Görev D, E, F — Kalıcı Krallık Kısmi-Sıfırlamalı Merge Sözleşmesi

- **Ortak Ön Koşul Değerlendirici:** `BuildMergePreview` ve `CommitPersistentMerge` birebir aynı değerlendiriciyi kullanır: geçerli oturum/fence, `keepLevel >= keepLevelCap`, yeterli Altın, `mergeCount < 3`, açık kullanıcı onayı (`confirmed == true`), `pendingIntents` boş, aktif raid/encounter/dungeon/duel/fetih engeli yok, `Unknown` kilidi yok.
- **Tek Atomik `UpdateAsync` İçinde Sıfırlananlar:**
  1. 5 normal kaynak (`Wood`, `Stone`, `Food`, `Gold`, `Iron`) tamamen `0` (başlangıç paketi yok).
  2. Fiziksel askerler `0`; fiziksel işçiler tam **2 başlangıç işçisi** (`generation = nextGen`).
  3. `trainingJobs` iadesiz temizlenir (`U03 #11`).
  4. Normal kaynak bekleyen ödülleri sıfırlanır; karma ödüller `SplitOnMerge` ile ayrılır (`U03 #9`).
  5. `kingdom.generation += 1` (eski nesil NPC emirleri `ValidateNpcGeneration` ile reddedilir).
- **Korunan 20 Kalıcı Bölüm:** `kingdomId`, `keepLevel`, köy binaları ve yerel koordinatları, `plotSize`, `wall`/kapılar, `skillTree`, `shards`, `collection` stage'leri, `activeRaceId`, `activeKingId`, `kingLevel`/`kingXP`/`equipment`, `dungeon`, `pity`, `royalSpinEntitlements`, `achievements`, `monuments`, `assignmentTemplates`, `armyGroups`, `constructionJobs`, `buffInventory`/`activeBuffs`, `paid` & `ProtectedMigrationCompensation` & `SplitOnMerge` korumalı bekleyen ödüller.
- **U03 #12 Görev Doldurma Önceliği (`AssignWorkersToSavedTemplates`):** `Food → Wood → Stone → Iron → OtherSaved` sırasıyla yalnızca geçerli, aktif, açık slotlu kayıtlı şablonlara yerleştirilir; yeni şablon üretilmez; kalanlar `Idle` kalır. `AssignNewlyTrainedNpc` R7 için aynı öncelik kancasını sunar.
- **Dış Dünya & 600sn Merge Koruması (`A08`):** `CreateExternalWorldMergeAdapter` aynı sunucuda fethedilen bölgeler, dış kamplar, savunma kuleleri, ileri kışlalar ve Kadim Kale sahipliğini koruyup nesli günceller. `kingdom.mergeProtectionUntil = now + 600` kalıcı zaman damgasıdır; çıkış/girişle sıfırlanmaz. `CanStartNpcRaidOnPlayer` (R13) ve `CanStartNewConquest` (R11) bu zaman damgasını sorgular.
- **Commit Sonrası Yeniden Kurulum:** `onPostCommitRebuild` başarısız olursa kalıcı DataStore işlemi **geri alınmaz**; `rebuildFailed = true` ve `requiresRebuildFromAuthoritative = true` döner.

---

## 6. Kabul Kriterleri Matrisi (`A05–A08`)

| Kriter | Offline Durum | Canlı Çalışma Zamanı | Üretim Aktivasyonu |
|---|---|---|---|
| **A05** (Age'siz erişim, M0–M3, Demir + Legacy Age 3, Kale tavanı & değiştirilemezliği) | `OfflineVerified` (`r4_progression_merge_tests.luau`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A06** (Atomik Merge, ön koşullar, 5 kaynak 0, 2 işçi/0 asker, dedup, Unknown freeze, non-rollback rebuild) | `OfflineVerified` (`r4_progression_merge_tests.luau`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A07** (20 kalıcı bölüm korunumu, U03 #9/#11/#12, stale NPC gen guard, R7 kancası) | `OfflineVerified` (`r4_progression_merge_tests.luau`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A08** (Aynı dünya dış sahiplik korunumu, 600sn kalıcı Merge koruması, aktif raid engeli, R11/R13 kancaları) | `OfflineVerified` (`r4_progression_merge_tests.luau`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |

---

## 7. Sonraki Aşama Bağımlılıkları (R5–R15)

- **R5 (Köy Alanı & Genişleme):** `ProgressionResolver.ResolveCapacities` (`plotMaxSize`, `buildingCountCap`, `maxBuildingLevel`, `maxWallLevel`) ve `ValidateKeepImmutability` sözleşmesini tüketir.
- **R6 (Süreli İnşaat Motoru):** `ProgressionResolver.BuildKeepUpgradeJobRequest` + `KingdomMergeService.StartKeepUpgrade` / `CompleteKeepUpgradeJob` sözleşmesini gerçek inşaat kuyruğu ve işçi hızlandırmasıyla bağlar.
- **R7 (NPC Otomasyonu & Eğitim):** `KingdomMergeService.AssignNewlyTrainedNpc` ve `ValidateNpcGeneration` sözleşmelerini kullanır.
- **R11 / R13 / R15 (Fetih, Baskın, Dünya Olayları):** `CreateExternalWorldMergeAdapter`, `CanStartNewConquest`, `CanStartNpcRaidOnPlayer` ve `activeConflictChecker` kancalarını bağlar.
