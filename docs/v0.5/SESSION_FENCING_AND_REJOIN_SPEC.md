# Idle Kingdoms V0.5 — Session Fencing & 5-Minute Rejoin Specification (R3.4)

**Durum:** İzole Sözleşme & Harness Uygulandı — `OfflineVerified` (`RuntimeVerificationPending` · `ProductionActivationBlocked`)  
**Hedef Modül:** `src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau`  
**Aktif Runtime Şeması:** `SchemaMigrations.SCHEMA_VERSION = 7` (v8 üretim aktivasyonu kapalı)

---

## 1. İki Ayrı Kavram: 180sn Oturum Kilidi vs 300sn Rejoin Rezervi

| Özellik | Oturum Kilidi (`SESSION_LOCK_TTL_SECONDS`) | Rejoin Rezervi (`REJOIN_RESERVE_TTL_SECONDS`) |
|---|---|---|
| **Süre** | `180 sn` | `300 sn` (5 dakika, `M11` / `A29`) |
| **Konum** | Kalıcı DataStore (`operations.sessionFence`) | Yalnızca yerel sunucu belleği (`CreateRejoinRegistry`) |
| **Yazma Yetkisi** | Evet (aktif `sessionId` + `serverWorldRunId` + `fenceGeneration` + `saveRevision` + `generation` + `now <= lockExpiresAt`) | **Hayır (`hasWriteAuthority = false`, `CanMutatePersistentData == false`)** |
| **Kapsam** | Tek oyuncunun yetkili kalıcı verisi | Aynı sunucudaki geçici dış dünya varlık rezervi (R11 entegrasyon noktası) |

---

## 2. Cross-Server Session Fence Sözleşmesi (`Task B`)

- **Temel Kimlikler:** `serverWorldRunId`, `sessionId`, `saveRevision`, `kingdom.generation`, `fenceGeneration`, `sessionLockExpiresAt`.
- **`AcquireSession`:** Sunucu saatine (`clockFn()` / `now`) göre tek atomik `UpdateAsync` ile kilit alır. Başka aktif oturum (`sessionId ~= req.sessionId and now < curExp`) varsa `SessionLockedByAnotherServer` döner; süresi dolmuşsa `fenceGeneration + 1`, `saveRevision + 1` ile devralır. CAS retry sırasında tüm kontroller yan etkisiz yeniden değerlendirilir.
- **`RenewSessionLock` / `ReleaseSession`:** Yalnızca `ValidateSessionAuthority` geçerse geçerlidir; eski sunucu veya eski generation asla yazamaz.
- **`HandleSessionLost`:** Yerel oturumu pasifleştirir, `MutationCoordinator:OnSessionLost(userId)` ile kuyruktaki mutasyonları iptal eder ve yerel rejoin rezervini siler (diğer oyuncuları etkilemez).

---

## 3. 5 Dakikalık Rejoin Yaşam Döngüsü (`Task C`, `M11` / `A29`)

1. **Ayrılış (`ExitSave` → `CreateReserve`):** Kilit bırakılır ve sunucu-içi 300 saniyelik geçici rezerv açılır (`hasWriteAuthority = false`).
2. **≤ 300 sn İçinde Aynı Sunucuya Dönüş (`TryReattachOnRejoin`):** Önce yeni oturumun yetkili DataStore kaydı doğrulanır (`ValidateSessionAuthority`). Doğrulandıktan sonra rezerv **tek seferlik** bağlanır (`reattachedOnce = true`, `oldCallbacksInvalidated = true`); ikinci bağlanma denemesi reddedilir (çift üretim/NPC/ödül yok).
3. **> 300 sn Sonra Dönüş (`ReserveExpired` / `PurgeExpiredReserves`):** Geçici dış rezerv temizlenir; kalıcı krallık verisi zarar görmez.
4. **Farklı Sunucuya Giriş (`CrossServerTakeoverInvalidated`):** Yeni sunucu kalıcı köy ve profili yükler; eski sunucudaki yerel rezerv geçersiz kılınır ve çift kaynak üretimi engellenir.

---

## 4. İzole Runtime Entegrasyon Harness'ı (`Task D`) & Üretim Aktivasyon Engelleri

`CreateIsolatedRuntimeHarness` tek yazıcı (`MutationCoordinator`) altında `LoadAndMigratePlayer`, `SettleReward`, `SettleDuelOrArena`, `Autosave`, `ExitSave`, `RunMerge`, `ReconcileAndSyncRam` ve `HandleSessionLost` akışlarını uçtan uca bağlar. Aktif v7 servislerine bağlı değildir (`V8_RUNTIME_ACTIVATED = false`).

**Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`):**
1. **F05 W6:** Olay tamamlama → ilk DataStore yazımı öncesi ani sunucu çökme penceresi.
2. **Canlı DataStore Doğrulaması:** `IdleKingdoms_Studio_V1` üzerinde gerçek `RunR3VerifySuite` ve çoklu istemci testleri (`RuntimeVerificationPending`).
3. **`R3.3.1-TD01`:** Uzun vadeli receipt retention / arşivleme tasarımı.
