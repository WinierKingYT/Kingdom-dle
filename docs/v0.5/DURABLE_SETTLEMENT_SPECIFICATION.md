# Idle Kingdoms V0.5 — DurableSettlement Specification (R3.3)

**Durum:** İzole Çekirdek Uygulandı — Offline/Statik Doğrulama Geçti (Canlı Runtime Aktivasyonu R3.4'e Ayrılmıştır)  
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

## 3. Atomik İşlem Sözleşmesi ve Sonuç Durumları

Tek `UpdateAsync` dönüşüm callback'i **saf ve retry-güvenlidir** (CAS çakışmasında Roblox callback'i tekrar çağırsa bile dış yan etki veya yeniden RNG üretmez; önceden sabitlenmiş `immutableOutcome` kullanılır):

| Durum | Anlamı | RAM / Yeniden Deneme Politikası |
|---|---|---|
| `Committed` | Yazım yetkili DataStore kaydında kesinleşti (`isDuplicate = true` ise idempotent tekrar). | RAM yetkili kayda göre kesinleştirilir. |
| `DefinitiveFailure` | Yazım kesinlikle gerçekleşmedi (fence/revision/cap/mismatch/pre-write hatası). | RAM değiştirilmez; hataya göre durdurulur veya düzeltilir. |
| `Unknown` | Post-write timeout veya belirsiz taşıma hatası; yazım gerçekleşmiş olabilir. | **Asla `DefinitiveFailure` sayılmaz ve yeni kimlikle tekrarlanmaz.** `ReconcileOperation` ile yetkili kayıt okunur (`Committed` veya `NotCommitted`). |
| `NotCommitted` | `ReconcileOperation` sonucunda işlemin yetkili kayıtta bulunmadığı doğrulandı. | `Unknown` kilidi kaldırılır; **aynı `operationId`** ile güvenle tekrar denenebilir. |

---

## 4. Receipt Ledger, Sınırlar ve Güvenli Epoch Sıkıştırması

- **Ayrı Defterler:** `operations.rewardReceipts` (varsayılan cap `200`), `operations.duelReceipts` (`200`), `operations.purchaseReceipts` (`500`).
- **Aynı ID + Aynı Parmak İzi:** `Committed` (`isDuplicate = true`), çift ödül yok.
- **Aynı ID + Farklı Parmak İzi:** `DefinitiveFailure` (`OperationContentMismatch`), sıfır mutasyon.
- **Kapasite Dolumu:** Eski makbuz **asla sessizce silinmez**; `DefinitiveFailure` (`ReceiptLedgerCapReached` / `PurchaseReceiptCapReached`) ile bloklanır.
- **Güvenli Sıkıştırma (`CompactReceipts`):** Yalnızca `reward` ve `duel` defterlerinde belirtilen `archiveUpToEpoch` değerine kadar olan makbuzları siler ve aynı `UpdateAsync` içinde `archivedRewardEpoch` / `archivedDuelEpoch` sınırını yükseltir. Arşivlenmiş epoch'tan gelen eski tekrarlar kalıcı olarak `ArchivedEpochOperationRejected` ile reddedilir. `purchaseReceipts` sıkıştırmaya kapalıdır.

---

## 5. Bekleyen Ödüller (U03 #9 & U05 #13)

- **Normal Kota:** `kingdom.pendingRewards.normal` için `50` kayıt sınırı; dolduğunda eski ödül silinmez (`PendingRewardQuotaFull`).
- **Muafiyetler:** `ProtectedMigrationCompensation` ve `kingdom.pendingRewards.paid` (`PaidEntitlement`) 50'lik normal kotadan muaftır.
- **Kısmi ve Tam Teslim (`ClaimPendingReward`):** Kararlı `rewardId` + benzersiz `claimOperationId` ile atomik kısmi teslim (`PartiallyDelivered`) ve tam teslim (`FullyDelivered`). Tam teslim edilen girdi `pendingRewards` listesinden temizlenir; orijinal grant ve claim makbuzları `rewardReceipts` içinde korunur.
- **Merge Politikası (`ApplyMergePendingRewardPolicy`):** `NormalResource` sıfırlanır; `SplitOnMerge` karma ödüllerde kaynaklar düşülüp shard/koleksiyon korunur; `ShardOrCollection`, `ProtectedMigrationCompensation` ve tüm `paid` kanalı korunur.

---

## 6. PurchaseReceipt Çekirdeği ve İzolasyon (R3.3-H & R3.3-I)

- `CommitPurchaseReceipt` yalnızca offline çekirdek sözleşmesidir (`PurchaseGranted` / `NotProcessedYet`). `MarketplaceService.ProcessReceipt` bağlantısı **yoktur** ve R3.3'te ücretli satış açılmamıştır.
- **v7 Gelecek Şema Koruması (`R3.3-I`):** Aktif v7 `SessionLockStore.SavePlayer` ve `SessionLockStore.ReleaseSessionLockOnly` fonksiyonlarına `oldData.schemaVersion > SCHEMA_VERSION` kontrolü eklenmiştir; böylece eski bir v7 sunucusu gelecekteki bir Schema v8 kaydının üzerine yazamaz.
