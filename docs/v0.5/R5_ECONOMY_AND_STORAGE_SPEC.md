# Idle Kingdoms V0.5 — R5 Kaynaklar, Depo ve Ekonomi Sistemi Sözleşmesi

**Durum:** `OfflineVerified` · `RuntimeVerificationPending` · `ProductionActivationBlocked`  
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması hâlâ **v7**)  
**Konfigürasyon Sürümü:** `V0.5-R5-PROVISIONAL-U04-U06` (`PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`)

---

## 1. Mimari ve Tek Otorite Sözleşmesi

R5 kapsamında oluşturulan üç yeni modül tamamen saf, bağımsız (`0` `require`, `0` doğrudan `DataStoreService`/`MarketplaceService` bağlaması) ve aktif v7 runtime servislerinden izole olarak tasarlanmıştır:

| Modül | Rol | Aktif v7 Etkisi |
|---|---|---|
| `src/ReplicatedStorage/Shared/EconomyConfigV05.luau` | 6 kaynak tanımı, hassasiyet/yuvarlama sözleşmesi, geçici U04 depo eğrileri, geçici U06 offline ve gıda sabitleri | Yok (izole) |
| `src/ServerScriptService/Services/Economy/EconomyLedgerService.luau` | Tek otoriteli ekonomi API'si (`GetBalance`, `GetCapacity`, `CanAfford`, `TrySpend`, `CommitAtomicSpend`, `CommitAtomicExchange`, `GrantProduction`, `GrantReward`, `ClaimPending`, `ComputeOfflineProduction`, `CommitOfflineProduction`, `EvaluateFoodWorkSpeed`, `BuildEconomyHudSnapshot`) | Yok (izole) |
| `src/StarterPlayer/StarterPlayerScripts/HUD/EconomyV05PanelHelper.luau` | Sunucu-yetkili ekonomi snapshot'ı için saf istemci biçimlendirme yardımcıları (`0` RemoteEvent, `0` döngü) | Yok (izole) |

Ek olarak R3 `DurableSettlement.luau` (Görev D: atomik 6-kaynak kapasiteli ödül taşması + `Shard` kapasiteli kısmi claim) ve R4 `KingdomMergeService.luau` (Görev G1/G2/G3 güvenlik onarımları) geriye uyumlu olarak genişletilmiştir.

---

## 2. Altı Kaynak ve Depo Kapasitesi (Görev A, B, C)

- **Normal Kaynaklar (`kingdom.resources`):** `Wood`, `Stone`, `Food`, `Gold`, `Iron` (5 kaynak).
- **Kalıcı Kaynak (`profile.shards`):** `Shard` (normal kaynak tablosunda yer almaz; normal üretim kaynağı değildir).
- **`IronOre` Yasaklı:** V0.5 ekonomi yolunda `IronOre` üretimi, harcaması ve eritme zinciri yoktur (eski v7 uyumluluğu aktif v7 kodunda korundu; migrasyon R3.2 sözleşmesini kullanır).
- **Demir Erişimi:** Merge 1 **veya** `U02 #2` onaylı `legacyEntitlements.ironAccessFromAge3`.
- **Atomik Harcama & Takas:** `TrySpend` ve `CommitAtomicSpend` çok kaynaklı harcamayı ya tamamen uygular ya tamamen reddeder (`NaN`/`Inf`/negatif/`IronOre`/bilinmeyen kaynak reddedilir). `CommitAtomicExchange` R17 için `priceEpoch` + kapasite kontrollü atomik değişim sağlar.
- **Yüksek Frekanslı Normal Üretim (`GrantProduction`):** RAM üzerinde çalışır (tick başına DataStore yazımı yok); `accepted = min(amount, max(0, capacity - balance))`, taşan kısım kaybolur (`overflowLost`), asla bekleyen ödül oluşturmaz.

---

## 3. Özel Ödüller ve Taşma Yönetimi (Görev D)

`EconomyLedgerService.GrantReward` ve `ClaimPending` mevcut R3 `DurableSettlement.CommitDurableReward` ve `ClaimPendingReward` motoruna canlı 6-kaynak `storageCapResolver` geçirir:
- Depoya sığan bölüm doğrudan bakiyeye, taşan bölüm aynı atomik `UpdateAsync` içinde `kingdom.pendingRewards` kaydına alınır.
- Normal özel ödüllerde `50` kota korunur (kota dolunca eski ödül silinmez); süre aşımı yoktur (`expiresAt = nil`); `ProtectedMigrationCompensation` kota muafiyetini korur; `PaidEntitlement` ayrı `paid` kanalındadır; karma ödüller `SplitOnMerge` politikasını korur.
- `ClaimPendingReward` artık `Shard` kapasitesini de zorunlu uygular (`StorageCapExceeded: Shard` veya `clampToStorageCap` ile gerçek boş alan kadar kısmi teslim).
- `R3.3.1-TD01` (uzun vadeli receipt retention) üretim aktivasyon engeli olarak korunur.

---

## 4. Çevrimdışı Üretim ve Gıda Etkisi (Görev E & F)

- **Süre & Verim:** Başlangıç `4 saat / %50`, Skill Tree (`OfflineCap`, `OfflineEfficiency`) ile en fazla `8 saat / %75`.
- **Kapsam:** Yalnız ana köydeki erişilebilir normal kaynaklar (`Wood`, `Stone`, `Food`, `Gold`, `Iron`); `Shard`, dış kamplar (`ExternalCamp`), süreli iksirler (`TimedPotion`), dış dünya/Hisar bonusları (`ExternalTerritory`, `AncientCitadel`) ve konumsal Kral aurası (`KingPositionalAura`) **hariçtir**. Doğrulanmış `EconomicGamePass` (sunucu doğrulamasıyla) dahil edilebilir.
- **İksir Süresi (`R10-05`):** `activeBuffs[].remainingOnlineSeconds` çevrimdışı sürede azalmaz.
- **Tekrar Teslimat Koruması:** `CommitOfflineProduction` kazançları ve `kingdom.lastAccountedAt = now` güncellemesini aynı fenced `UpdateAsync` içinde yazar; tekrar giriş veya yeniden denemede aynı periyot ikinci kez ödüllendirilmez.
- **Gıda Etkisi (`R03-06`):** Gıda `<= 0` ise gıda dışı işçi çalışma hızı `0.75`, normalde `1.00`; Gıda üretimi daima `1.00` (muaf); ordu gıda bakım maliyeti yoktur (`ARMY_FOOD_UPKEEP_ENABLED = false`); `alreadyAppliedTag` ile çift uygulama engellenir.

---

## 5. R4 Sınırlı Güvenlik Düzeltmeleri (Görev G1, G2, G3)

- **G1 (`StartKeepUpgrade` / `CompleteKeepUpgradeJob`):** 3 makbuz defteri + `pendingIntents` çapraz çakışma kontrolü, içerik parmak izi (`fingerprint`) doğrulaması, ortak `EconomyLedgerService.TrySpend` kullanımı, duplicate çağrısında yetkili kayıt dönüşü ve belirsiz adaptör hatasında zorunlu `Unknown` kilidi.
- **G2 (`CommitPersistentMerge`):** `activeConflictChecker` koordinatör kritik bölgesine alındı; `RecordSyncedState` yalnız dış dünya adaptörü ve `onPostCommitRebuild` başarıyla tamamlandıktan sonra çağrılır; rebuild hatasında DataStore geri alınmaz ancak `coordinator:SetUnknownState(...)` ile çakışabilecek mutasyonlar kilitlenir.
- **G3 (`CompleteKeepUpgradeJob`):** `ENABLED_IN_PRODUCTION == true` iken `job.r6CompletedVerified ~= true` olan tamamlama istekleri `R6ConstructionVerificationRequired` ile reddedilir.

---

## 6. Birleşik U01 / U04 / U06 Denge Karar Tablosu (GEÇİCİ — ONAYLANMAMIŞ)

> **UYARI:** Tüm sayısal eğriler `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` bayrağı altındadır; kullanıcı onayı olmadan kesin oyun dengesi kabul edilmez.

| Karar | Parametre | Geçici Geliştirme Önerisi | Durum |
|---|---|---|---|
| **U01** | Kale tavanları (`M0–M3`) | `Lv.5 / Lv.10 / Lv.15 / Lv.20` (Merge 4 yok) | Onay bekliyor |
| **U01** | Merge Altın bedelleri (`M1/M2/M3`) | `10.000 / 25.000 / 60.000 Altın` | Onay bekliyor |
| **U04** | `Wood / Stone / Food` depo kapasitesi | `600 + 200*KeepLv + floor(400 * 1.18^(BinaLv-1))` (`+10%/Skill`) | Onay bekliyor |
| **U04** | `Gold` depo kapasitesi (`GoldVault`) | `2000 + 2000*KeepLv + floor(3000 * 1.19^(VaultLv-1))` (`+10%/Skill`) | Onay bekliyor |
| **U04** | `Iron` depo kapasitesi (`IronVault`) | `300 + 100*KeepLv + floor(250 * 1.18^(VaultLv-1))` (`+10%/Skill`) | Onay bekliyor |
| **U04** | `Shard` profil kapasitesi | `500 + 500*Merge + 50*KeepLv + 100*SkillLv` (`M0 Lv.5: 750`, `M3 Lv.20: 3.000`) | Onay bekliyor |
| **U04** | Depo yükseltme maliyeti (`Lv.n`) | `Wood=floor(80*1.15^(n-1))`, `Stone=floor(60*1.15^(n-1))`, `Gold=floor(40*1.15^(n-1))` | Onay bekliyor |
| **U04** | Kapasite düşüşü politikası | `PreserveExistingBlockNewOverflow` (mevcut yüksek bakiye silinmez, yeni kazanç 0, harcama serbest) | Onay bekliyor |
| **U06** | Offline gıda eşiği hesabı | `PiecewiseDeterministicSegment` (Gıda 0'dan başlarsa `Food >= 1` olana dek `0.75x`, sonra `1.00x`) | Onay bekliyor |
| **U06** | Offline inşaat/eğitim etkisi | `onOfflineConstructionHook` hazır; tam inşaat motoru R6, NPC eğitimi R7 kapsamındadır | R6/R7'ye bağlı |

---

## 7. Görev H — Deterministik Ekonomi Simülasyonu Ölçümleri (`r5_economy_offline_tests.luau`)

- **S1/S3 (Yeni M0 → Kale Lv.2):** Maliyet `139W / 104S / 93F / 70G` ≤ Kapasite `800W / 4000G` · tahmini toplama süresi `8.7 dk`.
- **S2 (Merge Sonrası 0 Kaynak + 2 İşçi):** 1. dakika sonunda `Food = 18`, `Wood = 16`, gıda hızı `1.00x` (sıfır kaynakla kilitlenmeden toparlanma).
- **S4/S5 (Merge 1–3 & Tüm Lv.2–20 Kale/Depo Maliyetleri):**
  - Merge `0→1` (`Lv.5`): `10.000 G <= 18.016 G` kapasite (`OK`)
  - Merge `1→2` (`Lv.10`): `25.000 G <= 36.356 G` kapasite (`OK`)
  - Merge `2→3` (`Lv.15`): `60.000 G <= 66.259 G` kapasite (`OK`)
  - Tüm `Lv.2..20` Kale ve Depo yükseltme maliyetleri `Lv.(n-1)` erişilebilir kapasitesinin altında (`0` softlock).
- **S6/S7 (Kale Lv.5 Offline 4s/%50 vs 8s/%75):** 4s: `+1920W / +1440G` (`0W` kayıp) · 8s: `+2375W / +4320G` (`3385W` normal taşma kaybı, bekleyen ödül oluşmadı).
- **S8 (Shard Kapasitesi & 50 Kota):** `ShardCap M0(Lv.5) = 750`, `M3(Lv.20) = 3.000 >= Stage4Cost(600)`; normal bekleyen ödül kotası `50` ile sınırsız alternatif depo engelli.

---

## 8. Kabul Kriterleri Matrisi (`A09–A13`) & Sonraki Aşama Bağımlılıkları

| Kriter | R5 Offline Durum | Sonraki Aşama Bağımlılıkları | Canlı Durum |
|---|---|---|---|
| **A09** | `OfflineVerified` (`r5_economy_offline_tests`) | R17 tam pazar fiyat/stok katmanı | `RuntimeVerificationPending` |
| **A10** | `OfflineVerified` (`r5_economy_offline_tests`) | R9 `modifierHook` kalıcı/geçici bonus pipeline | `RuntimeVerificationPending` |
| **A11** | `OfflineVerified` (`r5_economy_offline_tests`) | R6 offline inşaat tamamlama kancası | `RuntimeVerificationPending` |
| **A12** | `OfflineVerified` (`r5_economy_offline_tests`) | R17 iksir aktivasyonu & R23 Game Pass doğrulama akışı | `RuntimeVerificationPending` |
| **A13** | `OfflineVerified` (`r5_economy_offline_tests`) | R6 süreli inşaat & R7 fiziksel işçi/asker eğitimi | `RuntimeVerificationPending` |
