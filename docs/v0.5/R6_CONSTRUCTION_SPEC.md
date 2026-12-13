# Idle Kingdoms V0.5 — R6 Süreli İnşaat, İşçi Hızlandırma ve Offline Tamamlama Sözleşmesi

**Durum:** `OfflineVerified` · `RuntimeVerificationPending` · `ProductionActivationBlocked`  
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması hâlâ **v7**)  
**Konfigürasyon Sürümü:** `V0.5-R6-PROVISIONAL-U06-U07` (`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`)

---

## 1. Mimari ve İzolasyon Sınırı

R6 kapsamında oluşturulan üç yeni modül saf, bağımsız (`0` `require`, `0` doğrudan `DataStoreService`/`MarketplaceService` bağlaması) ve aktif v7 runtime servislerinden izole olarak tasarlanmıştır:

| Modül | Rol | Aktif v7 Etkisi |
|---|---|---|
| `src/ReplicatedStorage/Shared/ConstructionConfigV05.luau` | İş durumları (`Queued/Building/Completed/Cancelled/Recoverable`), iş türleri, geçici U06/U07 hız/işçi/slot/iade parametreleri, bina ayak izleri, maliyet/süre eğrileri ve korunan ana yol hücreleri | Yok (izole) |
| `src/ServerScriptService/Services/Construction/ConstructionService.luau` | Ortak inşaat yaşam döngüsü (`StartConstruction`, `CompleteConstruction`, `CancelConstruction`, `AssignWorkersToJob`, `UnassignWorkerFromJob`, `ReleaseWorkersFromJob`, `ComputeEffectiveSpeed`, `AdvanceJobProgress`, `SimulateOfflineConstruction`, `PreserveConstructionOnMerge`, `CanMoveOrDemolishBuilding`, `BuildConstructionHudSnapshot`) | Yok (izole) |
| `src/StarterPlayer/StarterPlayerScripts/HUD/ConstructionV05PanelHelper.luau` | Sunucu-yetkili inşaat HUD snapshot biçimlendiricisi (`0` RemoteEvent, `0` döngü) | Yok (izole) |

---

## 2. Yaşam Döngüsü, Atomik Rezervasyon ve Tamamlama (Görev A, B, E)

- **Ortak İş Kaydı (`kingdom.constructionJobs`):** `jobId`, `completionId`, `kingdomId`, `generation`, `buildingId`, `jobType` (`NewBuilding`, `BuildingUpgrade`, `KeepUpgrade`, R7/R13 kancaları: `WallUpgrade`, `PlotExpansion`), `definitionId`, `targetLevel`, `slotIndex`, `localX/localZ`, `reservedCells`, `paidCost`, `totalWork`, `remainingWork`, `assignedWorkerIds`, `assignedWorkerTemplates`, `currentSpeed`, `lastProgressAt`, `status`.
- **Tek Atomik Başlatma (`StartConstruction`):** R3.4 fence + çapraz makbuz/`pendingIntents` çakışma + içerik parmak izi dedup + erişim (`ProgressionResolver`) + Kale/bina sayısı/slot tavanı + plot sınır/çakışma/ana yol doğrulaması + `EconomyLedgerService.TrySpend` + iş/alan rezervasyonu **tek `UpdateAsync`** içinde gerçekleşir. Başarısız başlangıçta kaynak kesilmez.
- **Yetkili Tamamlama (`CompleteConstruction`):** Yalnızca gerçek `remainingWork <= 0`, eşleşen `jobId` + `completionId` + `generation` ile tamamlanır; tek başına boolean (`r6CompletedVerified`) kanıt kabul edilmez (`KingdomMergeService.CompleteKeepUpgradeJob` da gerçek `remainingWork` ve `completionId` doğrulamasına geçirildi). Yeni bina tamamlanmadan üretmez; yükseltmede eski seviye tamamlanana kadar korunur; Kale yükseltmesinde `kingdom.keepLevel` ve `Keep` bina seviyesi birlikte güncellenir. Commit sonrası dünya modeli spawn hatasında DataStore geri alınmaz, `coordinator:SetUnknownState` ile çakışabilecek mutasyonlar kilitlenir.

---

## 3. İşçi Hızlandırma, Gıda ve Parçalı `remainingWork` (Görev C & D)

- **Slotlar:** Başlangıç 1 slot; Merge ile artış (`M0:1, M1:2, M2:2, M3:3`), Skill Tree `ExtraConstructionSlot` ve doğrulanmış `paidExtraConstructionSlots` (satış kapalı) entegrasyonu.
- **İşçi Atama Kuralları:** Aynı işçi iki inşaatta çalışamaz (`WorkerAlreadyOnConstruction`); eski nesil işçi reddedilir (`StaleWorkerGeneration`); atanan işçinin önceki üretim görevi `suspendedProductionTemplateId` ile askıya alınır ve iş bitince/iptal edilince geri verilir (aynı anda toplama + inşaat yok).
- **Parçalı İlerleme:** `AdvanceJobProgress` işçi sayısı/gıda/Merge değişiminden **önce** eski hızla geçen süreyi `remainingWork = max(0, remainingWork - elapsed * prevSpeed)` olarak işler; geçmiş süre yeniden hesaplanmaz. R5 gıda hızı kuralı (`0.75x`) tek kez uygulanır.

---

## 4. Offline İnşaat, Merge Korunması ve İptal (Görev F, G, H)

- **Offline İnşaat & R5 Kritik Düzeltmesi (`EconomyLedgerService`):** `onOfflineConstructionHook` artık izole `deepCopy(record)` alır; hook hata verirse veya `ok == false` dönerse hata yutulmaz, `CommitOfflineProduction` `UpdateAsync`'i iptal ederek `lastAccountedAt`'i ilerletmez. Başarılı olduğunda offline kaynaklar, inşaat ilerlemesi/tamamlamaları ve `lastAccountedAt` tek atomik `UpdateAsync` içinde yazılır (`activeBuffs.remainingOnlineSeconds` tüketilmez; tekrar girişte çift tamamlama yok).
- **Merge Korunması (`PreserveConstructionOnMerge`):** `KingdomMergeService.CommitPersistentMerge` içinde aktif inşaatların Merge öncesi çalışması işlenir, eski fiziksel işçi referansları temizlenir, `job.generation = nextGen` güncellenir, ödenmiş maliyet/alan rezervi/kalan iş korunur (`trainingJobs` iadesiz temizlenmeye devam eder).
- **İptal (`CancelConstruction`):** Yalnızca aktif iş iptal edilebilir; `CANCEL_REFUND_RATIO` (`0.50` geçici U07) tek seferlik idempotent iade edilir; slot, alan ve işçiler serbest bırakılır; mevcut bina ve Kale asla silinmez. `CanMoveOrDemolishBuilding` aktif inşaatlı binanın taşınmasını/yıkılmasını engeller.

---

## 5. Pending Intent Recovery Kapasite Kapanışı (Görev I)

- `EconomyLedgerService.CommitRewardIntent` fonksiyon kaydetmeden serileştirilebilir `overflowPolicy = { mode = "EconomyV05AllCaps", rewardId, category, rewardType, source }` kaydeder ve normal pending kotasını intent aşamasında rezerve eder.
- `DurableSettlement.RecoverPendingIntents(..., recoveryContext)` `overflowPolicy` taşıyan intent'leri `recoveryContext.storageCapResolver` ile yeniden kurar; resolver eksikse sessizce taşma korumasını düşürmek yerine fail-closed (`MissingStorageCapResolverForRecovery`) döner.

---

## 6. U06 / U07 Geçici Parametre Tablosu (ONAYLANMAMIŞ — ÜRETİMDE KAPALI)

`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`:

| Karar | Parametre | Geçici Geliştirme Değeri | Durum |
|---|---|---|---|
| **U07** | Sıfır işçi ilerlemesi & taban hızı | Açık (`ZERO_WORKER_BASE_SPEED = 0.25`) — 0-kaynak/pathfinding kilitlenmesini önler | Onay bekliyor |
| **U07** | İşçi azalan getiri hız eğrisi (1..5 işçi) | `{ 1.00, 1.55, 1.95, 2.25, 2.50 }` · Maks. hız `3.00` | Onay bekliyor |
| **U07** | Merge başına inşaat slotu | `M0: 1`, `M1: 2`, `M2: 2`, `M3: 3` (+ Skill / gelecekte maks. `2` ücretli slot) | Onay bekliyor |
| **U07** | İptal iade oranı | `%50` (`CANCEL_REFUND_RATIO = 0.50`, sunucu otoriteli) | Onay bekliyor |
| **U07** | Aktif inşaatlı bina taşıma/yıkma | `BlockWhileActiveConstruction` | Onay bekliyor |
| **U06** | Offline inşaat & depo tamamlama politikası | `FixedPreCompletionSnapshot` (çıkış hızı snapshot'ı; tamamlanan depo/üretim etkisi offline pencere sonrası uygulanır) | Onay bekliyor |
| **U06** | Offline inşaat verimi | `1.00` (4s→8s offline süre sınırına tabi) | Onay bekliyor |

---

## 7. Kabul Kriterleri Matrisi (`A14–A15`)

| Kriter | Offline Durum | Canlı Durum | Üretim Kapısı |
|---|---|---|---|
| **A14** (Atomik slot/alan/kaynak rezervi, işçi hızlandırma, çift görev/çift tamamlama engeli) | `OfflineVerified` (`r6_construction_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A15** (Offline inşaat + ekonomi atomik commit, Merge sonrası korunma, iptal/hata kurtarma) | `OfflineVerified` (`r6_construction_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
