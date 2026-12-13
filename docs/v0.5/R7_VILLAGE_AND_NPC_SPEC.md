# Idle Kingdoms V0.5 — R7 Köy Genişletme, Bina Yönetimi ve NPC Görev Sistemi Sözleşmesi

**Durum:** `OfflineVerified` · `RuntimeVerificationPending` · `ProductionActivationBlocked`  
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması hâlâ **v7**)  
**Konfigürasyon Sürümü:** `V0.5-R7-PROVISIONAL-U08-U14` (`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`)

---

## 1. Mimari ve İzolasyon Sınırı

R7 kapsamında oluşturulan üç yeni modül saf, bağımsız (`0` `require`, `0` doğrudan `DataStoreService`/`MarketplaceService` bağlaması) ve aktif v7 runtime servislerinden izole olarak tasarlanmıştır:

| Modül | Rol | Aktif v7 Etkisi |
|---|---|---|
| `src/ReplicatedStorage/Shared/VillageConfigV05.luau` | 12×12→20×20 kademeleri, 20×20 başlangıç rezervi, geçici U08/U14 işçi/asker/üretim kapasiteleri, eğitim maliyet/süreleri ve işçi durumları | Yok (izole) |
| `src/ServerScriptService/Services/Village/VillageNpcService.luau` | R10 20×20 dünya tahsis adaptörü, R13 sur sınır geometrisi, atomik `ExpandVillagePlot`, `ResolveNpcCapacities`, `StartTraining`/`CompleteTraining`, kalıcı görev şablonları, `DeliverWorkerLoad`, `HandleWorkerPathFailure`, G9.3 `MoveBuilding`/`DemolishBuilding`/`DismissNpc`, HUD snapshot | Yok (izole) |
| `src/StarterPlayer/StarterPlayerScripts/HUD/VillageV05PanelHelper.luau` | Sunucu-yetkili köy/NPC/kapasite/overcap HUD biçimlendiricisi (`0` RemoteEvent, `0` döngü) | Yok (izole) |

---

## 2. Köy Tahsisi, Genişleme ve Yerleşim (Görev A & B)

- **Yerel Uzay & 20×20 Rezerv:** `CreateWorldPlotReservationRegistry(20)` köy doğuşunda tam `20×20` alan ayırır; başka oyuncunun alanıyla çakışmayı (`PlotReserveCollision`) engeller. `LocalToWorld` / `WorldToLocal` farklı sunucu konumlarında bina `localX/localZ` koordinatlarını korur.
- **Atomik Genişleme (`ExpandVillagePlot`):** `12→14→16→18→20` sıralı kademeler; `ProgressionResolver.EvaluateAccess` (`PlotSize14..20`) + `EconomyLedgerService.TrySpend` + `kingdom.plotSize` güncellemesi tek `UpdateAsync` içinde, `rewardReceipts` dedup ile. Mevcut bina koordinatları, inşaat işleri, görev şablonları ve Kale korunur; `BuildWallBoundaryContract` R13 sur/kapı geometrisini döndürür.

---

## 3. Kapasite, Overcap, Süreli Eğitim ve Görev Şablonları (Görev C–I)

- **Tek Otoriteli Kapasite (`ResolveNpcCapacities`):** Bina sayısı (`buildings + active NewBuilding`), İşçi (`BASE=2 + Evler`, `living + reservedTraining`), Sınıf bazlı Asker (`Barracks→Infantry`, `Stable→Cavalry`, `ArcheryRange→Archer`, `MageAcademy→Mage` — sınıflar birbirinin kapasitesini kullanamaz) ve Üretim binası slot/hız/taşıma değerleri (R9 `modifierHook` kancalı).
- **Overcap (`R10-07` & `U14`):** Kapasite düşünce mevcut NPC'ler silinmez, yeni eğitim engellenir, diğer sınıflar etkilenmez. Devam eden ödenmiş eğitim işleri sessizce silinmez (`CompleteAlreadyPaidTrainingNoSilentLoss`); aktif eğitimli bina yıkımı geçici olarak engellenir.
- **Süreli Eğitim (`StartTraining` / `CompleteTraining`):** Tek atomik ücret + `trainingJobs` rezervasyonu; varyant sahipliği sunucudan (koleksiyon çağı Age'den bağımsız); gerçek `now >= completesAt` + `completionId` + `generation` doğrulaması; tamamlanınca yeni işçi `AssignNewlyTrainedNpc` ile geçerli açık şablona yerleştirilir; post-commit spawn hatasında DataStore geri alınmadan `Unknown` kilidi açılır.
- **Kalıcı Görev Şablonları & Üretim (`ValidateAssignmentTemplate`, `DeliverWorkerLoad`):** Başka dünyaya taşınmayan dış hedefler `ReconcileTemplatesOnWorldJoin` ile `SuspendedExternal` olur (aynı ID'li yeni hedefe otomatik bağlanmaz). İnşaat işçisi aynı anda kaynak teslim edemez (`WorkerBusyBuilding`), aynı `loadId` iki kez teslim edilemez.
- **G9.3 Uyarlaması (`MoveBuilding`, `DemolishBuilding`, `DismissNpc`):** Kale taşınamaz/yıkılamaz; aktif inşaat/eğitim bulunan bina korunur; yıkımda NPC'ler ve yüksek depo bakiyesi silinmez, geçersiz şablonlar `Unresolved` olur.

---

## 4. R6 Güvenlik Düzeltmeleri (Görev J1, J2, J3)

- **J1 (`ConstructionService.AdvanceJobProgress` / `SimulateOfflineConstruction` / `PreserveConstructionOnMerge`):** `job.lastProgressAt = math.max(lastAt, now)` ile zaman damgası kesin monoton hale getirildi.
- **J2 (`validateJobForCompletion`):** `SimulateOfflineConstruction` artık online `CompleteConstruction` ile ortak doğrulamayı kullanır; eksik/bozuk/eski nesil/tavan üstü işler ücretsiz tamamlanamaz (`OfflineCompletionRejected`).
- **J3 (`ReleaseWorkersFromJob` / `UnassignWorkerFromJob`):** Askıya alınan şablon yalnızca `CanRestoreWorkerToTemplate` (aktif, geçerli hedef, doğru dünya, açık slot) onaylarsa geri yüklenir; aksi halde işçi güvenli `Idle` durumuna geçer.

---

## 5. Birleşik U01 / U04 / U06 / U07 / U08 / U14 Denge Tablosu (GEÇİCİ — ONAYLANMAMIŞ)

`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`:

| Karar | Parametre | Geçici Öneri | Durum |
|---|---|---|---|
| **U01** | Kale tavanı (`M0–M3`) / Merge Altın | `Lv.5/10/15/20` · `10k / 25k / 60k G` | Onay bekliyor |
| **U04** | 6-kaynak depo & düşüş politikası | `Wood/Stone/Food/Gold/Iron/Shard` eğrileri · `PreserveExistingBlockNewOverflow` | Onay bekliyor |
| **U06** | Offline gıda / inşaat / eğitim | `PiecewiseDeterministicSegment` · `FixedPreCompletionSnapshot` · `ALLOW_OFFLINE_TRAINING_COMPLETION = false` | Onay bekliyor |
| **U07** | İnşaat hızı / slot / iptal iadesi | 0-işçi `0.25x`, 1..5 işçi `{1.00..2.50}`, slot `1/2/2/3`, iade `%50` | Onay bekliyor |
| **U08** | Köy genişleme (`14/16/18/20`) | Keep `5/10/15/20`, Merge `0/1/2/3`, `EXPANSION_MODE = "Instant"` (maliyetler erişilebilir R5 depo tavanı altında) | Onay bekliyor |
| **U08** | Ev işçi & üretim slotları | `BASE=2`, Ev `2 + (Lv-1)`, üretim binası `2 + floor((Lv-1)/2)` slot | Onay bekliyor |
| **U14** | Sınıf kapasitesi & overcap in-flight | `Barracks 4+2/lv`, `Stable 3+2/lv`, `Archery 4+2/lv`, `Mage 3+1/lv` · `CompleteAlreadyPaidTrainingNoSilentLoss` | Onay bekliyor |

---

## 6. Kabul Kriterleri Matrisi (`A16–A19`)

| Kriter | Offline Durum | Canlı Durum | Üretim Kapısı |
|---|---|---|---|
| **A16** (12×12→20×20 genişleme, 20×20 rezerv, yerel koordinat korunumu, çakışma/yol reddi) | `OfflineVerified` (`r7_village_npc_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A17** (Sınıf bazlı kapasite, yaşayan+rezervli eğitim, overcap koruması, tekil eğitim) | `OfflineVerified` (`r7_village_npc_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A18** (Merge şablon doldurma, dış hedef askıya alma, inşaat/üretim ayrımı, yük dedup) | `OfflineVerified` (`r7_village_npc_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A19** (G9.3 taşıma/yıkma/terhis, Kale koruması, aktif iş engeli) | `OfflineVerified` (`r7_village_npc_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
