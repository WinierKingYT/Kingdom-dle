# Idle Kingdoms V0.5 — DurableSettlement Specification (R3.3)

**Durum:** İzole Çekirdek + R3.3.1 Güvenlik Kapanışı Uygulandı — Offline/Statik Doğrulama Geçti (Canlı Runtime Aktivasyonu R3.4'e Ayrılmıştır)  
**Hedef Modül:** `src/ServerScriptService/Services/Persistence/DurableSettlement.luau`  
**Hedef Şema:** `SchemaV8` (`schemaVersion = 8`, aktif üretim şeması `SchemaMigrations.SCHEMA_VERSION = 7` korunur)

---

## 1. Kapsam ve Dürüstlük Sınırı (F05 Hata Pencereleri)

R3.3-A gerçek kaynak kodu denetimi sonucunda mevcut v7 akışında altı F05 hata penceresi belgelenmiştir:

| Pencere | Kaynak Konumu | Risk | R3.3 Kapsamı |
|---|---|---|---|
| **W1** | `EncounterService.luau`, `WorldBossService.luau` | RAM mutasyonu (`AddResources`, `AddShards`, `AddPlayerXP`, `MarkEncounterFirstClear`) `SavePlayer` öncesinde yapılır; yazım öncesi çökme ödülü DataStore'da kaybeder. | `CommitDurableReward` tek atomik `UpdateAsync` ile çözer (R3.4'te bağlanır). |
| **W2** | `EncounterService.luau` (`pendingPersistRewardIds`), `WorldBossService.luau` | Bekleyen persist listeleri yalnızca RAM'dedir; disconnect veya çökmede silinir. | `operations.pendingIntents` + `RecoverPendingIntents` ile dayanıklı kurtarma sözleşmesi eklendi. |
| **W3** | `DuelService.luau` (`finalizeDuel`) | Düello/Arena sonuçları yalnızca RAM'e yazılır (`SavePlayer` çağrılmaz); `<=120s` autosave penceresinde çökmede kaybolur. | `CommitDuelResult` / `CommitArenaResult` tek atomik `UpdateAsync` ile çözer. |
| **W4** | `ProfileSanitizer.luau` (`MAX_RECENT_REWARD_IDS = 32`, `MAX_RECENT_DUEL_IDS = 32`) | Sınırlı 32 elemanlı FIFO halkası eski kimlikleri sessizce atar; kalıcı ödül veya `ProcessReceipt` dedup'ı için uygun değildir. | Ayrı `rewardReceipts` / `duelReceipts` / `purchaseReceipts` defterleri + güvenli epoch sıkıştırması (`CompactReceipts`). |
| **W5** | `Bootstrap.server.luau` (autosave) vs `SessionLockStore.SavePlayer` | Oyuncu bazında ortak mutasyon kuyruğu yoktur; eski RAM snapshot'ı yeni dayanıklı ödülü ezebilir. | `MutationCoordinator` + `CoordinateSaveSnapshot` sıkı `saveRevision` kilidi. |
| **W6** | **Önlenemez Cross-Key / Pre-Intent Penceresi** | Dünya/Encounter olayının RAM'de tamamlanması ile ilk dayanıklı DataStore yazımı (`CommitIntent` veya `CommitDurableReward`) arasındaki ani sunucu çökmesi. | **Roblox DataStore tek anahtarlı olduğundan bu pencere %100 kapatılamaz.** Oyuncuya kesin ödül bildirimi ancak `Committed` sonrası verilmelidir. |

> **Önemli:** R3.3 offline in-memory adaptör testleri ile doğrulanmıştır. Bu sonuçlar canlı Roblox DataStore servis garantisi veya F05'in üretimde tamamen kapandığı anlamına **gelmez**.

---

## 2. Per-Player MutationCoordinator Sözleşmesi

`DurableSettlement.CreateCoordinator()` global kilit olmadan oyuncu (`userId`) bazında münhasır sıralama sağlar:

- **Desteklenen 11+ İşlem Türü:** `SavePlayer`, `ExitSave`, `Merge`, `NewWorld`, `DurableReward`, `DuelResult`, `ArenaResult`, `PurchaseReceipt`, `PendingRewardClaim`, `OfflineRewardAccounting`, `SessionRelease` (+ `CommitIntent`, `CompactReceipts`).
- **Global Kilit Yok:** Farklı `userId`'ler birbirini asla engellemez.
- **Re-entrancy Koruması:** Aktif callback içinden aynı `userId` için iç içe çağrı `DefinitiveFailure` (`ReentrantMutationBlocked`) döner; deadlock oluşmaz.
- **Unknown Dondurma Kapısı:** Post-write timeout veya ağ hatası (`Unknown`) oluştuğunda ilgili `userId` için tüm çakışabilecek mutasyonlar `ReconcileOperation` tamamlanana kadar `Unknown` ile engellenir.
- **Hata/Disconnect/SessionLost Temizliği:** `pcall` garantisi ile kilit her durumda serbest bırakılır; `OnSessionLost` ve `OnPlayerDisconnect` kuyruktaki bekleyen işleri `DefinitiveFailure` ile iptal eder.
- **Test Oturumu İzolasyonu:** `SetTestSession(userId, true)` gerçek DataStore çağrılarını sıfır yazım ile `TestSessionBlocked` olarak reddeder.

---

## 3. Atomik İşlem Sözleşmesi, Zorunlu Fencing ve Sonuç Durumları

- **Zorunlu Fencing (`R3.3.1-D`):** Tüm yetkili oyuncu mutasyonlarında (`CommitIntent`, `CommitDurableReward`, `CommitDuelResult`, `CommitArenaResult`, `CommitPurchaseReceipt`, `ClaimPendingReward`, `CoordinateSaveSnapshot`, `CoordinateMergeTransition`) `expectedSessionId`, `expectedRevision` (tam eşitlik: hem eski hem gelecek revision reddedilir), `expectedGeneration` ve `now` (`now <= sessionLockExpiresAt`) zorunludur. Çakışmada `conflict = true`, `authoritativeRevision` ve `authoritativeGeneration` döndürülür.
- **Snapshot İzin Listesi (`CoordinateSaveSnapshot`):** Yalnızca açık izin listesindeki (`ALLOWED_SNAPSHOT_KINGDOM_KEYS`) oynanış alanları yazılabilir (`pendingRewards`, `kingdomId`, `generation`, `operations` ve bilinmeyen alanlar `ForbiddenSnapshotField` ile reddedilir). Başarılı kayıtta `operations.lastSaveOperationId` güncellenir.
- **Hata Sınıflandırması (`R3.3.1-C`):** Hata mesajındaki anahtar kelimelere güvenilmez. `UpdateAsync` dönüşümünün `meta.aborted` veya yazım öncesi açık `definitivePreWrite = true` kanıtı dışındaki tüm adaptör hataları fail-closed olarak `Unknown` döndürür.
- **Önbellek Atlayan Uzlaştırma ve Kanıt-Bağlı RAM Kapısı (`ReconcileOperation`, `R3.3.1-C` / `R3.4-A2,A3`):** `SessionLockStore.VerifyAuthoritativeRecord` kalıbıyla salt-okunur `UpdateAsync` (`return nil`) kullanır; sıradan `GetAsync` önbelleğine dayanmaz ve `operationKind` zorunludur. `SavePlayer`/`ExitSave` için yalnızca `op.lastSaveOperationId == req.operationId` (`Committed`) veya `curRev == minExpectedRevision` (`NotCommitted`) kabul edilir; başka işlemle revision ilerlediyse yanlış `Committed` üretilmez ve `SaveOutcomeIndeterminate` ile `Unknown` korunur. `ReconcileOperation` her yetkili okumada `(userId, operationId, sessionId, generation, revision)` bağlamlı tek-kullanımlık `proofToken` üretir (`RecordAuthoritativeProof`); `CompleteRamReconciliation` geçerli ve tüketilmemiş `proofToken` olmadan `Unknown` kapısını açamaz ve eski kanıtlar tekrar kullanılamaz.

Tek `UpdateAsync` dönüşüm callback'i **saf ve retry-güvenlidir** (CAS çakışmasında Roblox callback'i tekrar çağırsa bile dış yan etki veya yeniden RNG üretmez; önceden sabitlenmiş `immutableOutcome` kullanılır):

| Durum | Anlamı | RAM / Yeniden Deneme Politikası |
|---|---|---|
| `Committed` | Yazım yetkili DataStore kaydında kesinleşti (`isDuplicate = true` ise idempotent tekrar). | RAM yetkili kayda göre kesinleştirilir. |
| `DefinitiveFailure` | Yazım kesinlikle gerçekleşmedi (fence/revision/cap/mismatch/pre-write hatası). | RAM değiştirilmez; hataya göre durdurulur veya düzeltilir. |
| `Unknown` | Post-write timeout veya belirsiz taşıma hatası; yazım gerçekleşmiş olabilir. | **Asla `DefinitiveFailure` sayılmaz ve yeni kimlikle tekrarlanmaz.** `ReconcileOperation` ile yetkili kayıt okunur (`Committed` veya `NotCommitted`). |
| `NotCommitted` | `ReconcileOperation` sonucunda işlemin yetkili kayıtta bulunmadığı doğrulandı. | `Unknown` kilidi kaldırılır; **aynı `operationId`** ile güvenle tekrar denenebilir. |

---

## 4. Receipt Ledger, Intent Güvenliği ve Sıkıştırma Kararı (`R3.3.1-A/B`)

- **Ayrı Defterler & Çapraz Çakışma Koruması:** `operations.rewardReceipts` (`200`), `operations.duelReceipts` (`200`), `operations.purchaseReceipts` (`500`). Tüm `Commit*` ve `CommitIntent` yolları üç defter ve `recentTransitions` boyunca `operationId` çakışmasını (`OperationIdLedgerCollision`) ve mevcut `pendingIntents` tür/parmak izi eşleşmesini (`IntentContentMismatch`) doğrular.
- **Kapasite Rezervasyonu & Claim Ayrımı (`R3.4-A1`):** `CommitIntent` yalnızca kurtarılabilir türleri (`DurableReward`, `DuelResult`, `ArenaResult`, `PurchaseReceipt`) doğrulanmış `immutableOutcome` ile kabul eder. `rewardReceiptCap` yalnızca yeni ödül grant makbuzlarını (`kind ~= "PendingRewardClaim"`) + bekleyen intent rezervlerini sayar; önceden kazanılmış pending ödüllerin claim edilmesi kabul edilmiş intent'leri asla aç bırakmaz ve kabul edilmiş eşleşen bir intent'in yerleşimi yeni-grant kapısıyla bloke edilmez. `ClaimPendingReward` ayrıca `pendingIntents[operationId]` çakışmasını (`IntentOperationIdCollision`) reddeder.
- **Sıkıştırma Devre Dışı (`R3.3.1-B`) & Claim Büyüme Değerlendirmesi:** `CompactReceipts` güvenli harici arşiv altyapısı olmadan tekrar işlem riskini önlemek için devre dışı bırakılmıştır (`ReceiptCompactionDisabled`; sıfır yazım, sıfır silme, `archived*Epoch` ilerletilmez; `purchaseReceipts` silme yasağı korunur). Mevcut bir kayıtta `archived*Epoch > 0` ise `epoch == nil` (`EpochRequiredWhenArchiveActive`) ve `epoch <= archivedEpoch` (`ArchivedEpochOperationRejected`) reddedilir. `PendingRewardClaim` makbuzları silinmediğinden çok sık mikro kısmi claim'ler uzun ömürde defteri büyütebilir; bu risk `R3.3.1-TD01` kapsamında üretim aktivasyon engeli olarak izlenir.
- **Teknik Borç (Uzun Vadeli Retention):** Kalıcı harici arşiv DataStore'u veya sunucu-atanmış monotonik epoch token tasarımı R3.4+ / üretim açılımı öncesinde çözümlenmesi gereken açık teknik borçtur.

---

## 5. Bekleyen Ödüller ve Merge Politikası (U03 #9, U05 #13, `R3.3.1-E`)

- **SchemaV8 Sınıflandırma Eşliği:** `CommitDurableReward` ve `ApplyMergePendingRewardPolicy` tüm bekleyen ödülleri `SchemaV8.ClassifyPendingReward` kurallarıyla sınıflandırır; `collectionIds` kanonik tekil string dizisi olarak tutulur.
- **Normal Kota & Muafiyetler:** `kingdom.pendingRewards.normal` için `50` kayıt sınırı (intent rezervi dahil); dolduğunda eski ödül silinmez (`PendingRewardQuotaFull`). `ProtectedMigrationCompensation` ve `kingdom.pendingRewards.paid` (`PaidEntitlement`) 50'lik normal kotadan muaftır.
- **Ledger Doluyken Önceden Kazanılmış Haklar:** `ClaimPendingReward` önceden kazanılmış bekleyen ödüllerin teslimini `rewardReceiptCap` yüzünden bloke etmez (idempotency makbuzu `rewardReceipts`'e yazılmaya devam eder).
- **Depo Kapasitesi & Kısmi Teslim (`ClaimPendingReward`):** Opsiyonel `storageCaps` ile kısmi teslimat desteklenir (`PartiallyDelivered`, `partialDelivery.claimCount`, teslim edilecek yer yoksa `StorageCapFullNothingDeliverable`).
- **Merge Politikası (`ApplyMergePendingRewardPolicy` & `CoordinateMergeTransition`):** `NormalResource` sıfırlanır; `SplitOnMerge` karma ödüllerde orijinal `items` muhasebesi korunarak yalnızca `remaining.resources` sıfırlanır (`partialDelivery.mergeResetResources` kaydedilir); `ShardOrCollection`, `ProtectedMigrationCompensation` ve tüm `paid` kanalı korunur. Çözülmemiş `pendingIntents` varken Merge `PendingIntentsMustBeSettledBeforeMerge` ile engellenir.

---

## 6. PurchaseReceipt Çekirdeği ve İzolasyon (R3.3-H & R3.3-I)

- `CommitPurchaseReceipt` yalnızca offline çekirdek sözleşmesidir (`PurchaseGranted` / `NotProcessedYet`). `MarketplaceService.ProcessReceipt` bağlantısı **yoktur** ve R3.3'te ücretli satış açılmamıştır.
- **v7 Gelecek Şema Koruması (`R3.3-I`):** Aktif v7 `SessionLockStore.SavePlayer` ve `SessionLockStore.ReleaseSessionLockOnly` fonksiyonlarına `oldData.schemaVersion > SCHEMA_VERSION` kontrolü eklenmiştir; böylece eski bir v7 sunucusu gelecekteki bir Schema v8 kaydının üzerine yazamaz.
