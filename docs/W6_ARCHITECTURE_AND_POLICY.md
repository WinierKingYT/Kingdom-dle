# Idle Kingdoms — W6.0 Mimari Analiz & Dünya Oturumu Politikası

**Tarih:** 2026-12-06  
**Referans Commit:** `eb7885e` (W5 tamamlandı)  
**Kapsam:** Kalıcı oyuncu profili (`PersistentProfile`) ile geçici medeniyet verisinin (`ActiveCivilization`) ayrılması, dünya kimlikleri, Roblox sunucu/kayıt altyapısı politikası ve gelecekteki M1 Merge hazırlığı.

---

## 1. Mevcut Schema v6 Alan Envanteri & Servis Bağımlılık Haritası

### A. Schema v6 Kayıt Alanları (`PlayerStateService.luau`, anahtar: `player_<userId>`)
| Alan | Kategori (W6.1 Hedefi) | Açıklama |
| :--- | :--- | :--- |
| `schemaVersion` | Metadata | Kayıt sürümü (`6 → 7`) |
| `sessionId`, `sessionLockExpiresAt`, `saveRevision`, `lastSavedAt` | `SessionMetadata` | Atomik `UpdateAsync` oturum kilidi (`180 sn` lease) ve bayat sunucu koruması |
| `rng` (`collection`, `activeVariant`, `equipped`, `shards`) | **`PersistentProfile`** | Kalıcı koleksiyon sahipliği, aktif kozmetik/ekipman tercihleri, Shard |
| `age` | **`ActiveCivilization`** | Mevcut medeniyet çağı (`1..2`) |
| `resources` (`Wood`, `Stone`, `Food`, `Gold`) | **`ActiveCivilization`** | Mevcut dünyadaki cüzdan |
| `passiveIncome` (`fractionalGold`) | **`ActiveCivilization`** | Merkezi pasif altın kesirli artığı |
| `buildings` | **`ActiveCivilization`** | Ana köy 12×12 binaları (`House Lv.1–3`, `Barracks`) |
| `camps` | **`ActiveCivilization`** | Açık dünya üretim kampları (`LumberCamp`, `MiningCamp`, `anchorNx/Nz`, `pendingPlacement`) |
| `defenses` | **`ActiveCivilization`** | Açık dünya savunma kuleleri (`ArcherTower`, `anchorNx/Nz`, `pendingPlacement`) |
| `civilizationSkills` | **`ActiveCivilization`** | Medeniyet Skill Tree seviyeleri |
| `workers` | **`ActiveCivilization`** | İşçi atamaları ve kamp üyelikleri |
| `combat` (`campConquered`, `soldiers` + `assignedGuardCampId`) | **`ActiveCivilization`** | Fetih durumu, askerler ve kamp muhafızlığı |

### B. Servis Bağımlılık Haritası
- **Oyuncu Kimliği (`UserId`) + Kalıcı Profil:** `PlayerStateService` (`persistentProfiles`), `RNGService` (kalıcı koleksiyon/Shard/ekipman), `BuildingService.CheckUnlockAccess` (`MergeCount` sağlayıcısı üzerinden).
- **Aktif Medeniyet (`CivilizationRunId`):** `EconomyService`, `PassiveIncomeService`, `SkillService`, `BuildingService` (köy/kamp/kule kayıtları), `UnitService`, `CombatService` (asker/muhafız/fetih), `KingService` (can/konum; ekipman statlarını kalıcı `RNGService`'den okur).
- **Fiziksel Sunucu / Ortak Dünya (`WorldRunId` / `JobId`):** `PlotService` (4 plot tahsisi), `NavigationService` (çalışma zamanı A\* grid), `ResourceService` (ortak bölge düğümleri), `CombatService` (açık dünya mob örnekleri), `WorldSessionService` (mantıksal `serverWorldRunId` ve geçiş koordinasyonu).

### C. Mevcut Güvenlik Mekanizmaları (Korunur)
1. **Atomik `UpdateAsync` Oturum Kilidi:** `SESSION_LOCK_TTL = 180 sn`, `sessionId` ve artan `saveRevision` kontrolü.
2. **Initialization Koruması:** `playerInitialized` bayrağı işaretlenmeden `SavePlayer` reddedilir; `NoFreePlot` veya `pcall` init hatasında `ReleaseSessionLockOnly` yalnızca kilidi temizler.
3. **Çakışma & Kilitlenme Koruması:** `saveInProgress` seri hale getirme, `SessionLost` durumunda `EconomyService.LockPlayer` + `PassiveIncomeService.CleanupPlayer`, Studio testlerinde `IdleKingdoms_Studio_V1` DataStore izolasyonu ve `MarkTestSession` çıkış kilit serbest bırakma.

---

## 2. Kimlik Ayrımı

- **`UserId`:** Roblox oyuncusunun kalıcı kimliği.
- **`WorldRunId`:** Mantıksal ortak dünya kimliği (`World_<GUID>`). Aynı dünyadaki oyuncular paylaşabilir; fiziksel sunucudan bağımsızdır ve sunucu otoritesinde üretilir.
- **`CivilizationRunId`:** Oyuncunun belirli bir dünyadaki medeniyet koşusunun kimliği (`Civ_<GUID>`). Yeni dünya veya Merge başlangıcında sunucu otoritesinde yenilenir.
- **`JobId`:** Geçici fiziksel Roblox sunucu örneği kimliği (`game.JobId`). Asla kalıcı dünya kimliği olarak kaydedilmez; `JobId` değişimi tek başına medeniyeti sıfırlamaz.

---

## 3. Dünya Oturumu Politikaları

| Senaryo | W6 Politikası | Not / Sınırlama |
| :--- | :--- | :--- |
| **Normal Giriş** | Geçerli `ActiveCivilization` varsa kaldığı yerden devam eder (`Resume`). | Mevcut tüm binalar, kamplar, kuleler, kaynaklar, Skill Tree ve muhafızlar korunur. |
| **Bağlantı Kopması** | Asla yeni dünya başlangıcı sayılmaz. Yeniden bağlanınca son geçerli kayıttan devam eder. | `SESSION_LOCK_TTL` içinde aynı sunucuya/başka sunucuya dönüşte kilit çatışması önlenir. |
| **Yeni Dünya Başlat** | Yalnızca oyuncunun açık onayı (`confirmed = true`) ve benzersiz `transitionId` ile çalışır. `PersistentProfile` korunur; `ActiveCivilization` sıfırlanır; **`MergeCount` artmaz**. | Üretimde varsayılan kapalıdır (`Config.WORLD_SESSION.ALLOW_NEW_WORLD_IN_PROD = false`); kullanıcı onayı olmadan açılmaz. |
| **Arkadaşına Katılma** | W6 prototipinde oyuncu başına **tek aktif medeniyet** vardır. Farklı dünyaya geçiş mevcut medeniyeti terk etmeyi gerektirir ve ileride açık onay gerektirir. | W6 UI'da sahte/çalışmayan "Arkadaşına Katıl" butonu gösterilmez. |
| **Sunucu Kapanması** | Otomatik Merge veya dünya silinmesi değildir; `BindToClose` son geçerli kaydı yazar ve sonraki girişte `ActiveCivilization` kurtarılır. | **Sınırlama:** Ortak dünya kaynak düğümü kapasiteleri W6'da DataStore'a yazılmaz (Bkz. Bölüm 5). |
| **Boş Dünya** | Tüm oyuncular ayrıldığında zorunlu dünya ömrü veya otomatik sıfırlama uygulanmaz. | İleride `WorldRunId` kayıt katmanı açıldığında değerlendirilecektir. |

---

## 4. Resmi Roblox Altyapı Araştırması (`create.roblox.com/docs`)

1. **`TeleportService` & `TeleportOptions.ReservedServerId`:**
   - Eski `TeleportService:ReserveServerAsync()` ve `TeleportOptions.ReservedServerAccessCode` **deprecated** durumdadır; yeni sistemlerde kullanılmamalıdır.
   - Güncel standart: Sunucu `HttpService:GenerateGUID(false)` ile bir `ReservedServerId` üretir, `teleportOptions.ReservedServerId` alanına yazar ve `TeleportService:TeleportAsync(placeId, players, teleportOptions)` çağırır. İlk çağrı ayrılmış sunucuyu başlatır; aynı `ReservedServerId` sonraki çağrılarda oyuncuları aynı aktif sunucuya yönlendirir.
   - `TeleportOptions` üzerinde yalnızca tek yönlendirme özelliği (`ReservedServerId`, `VipServerId`, `ServerInstanceId`, `ShouldReserveServer`) aynı anda ayarlanabilir.
   - **`TeleportData` Güvenliği:** İstemci üzerinden taşındığı için asla yetkili ilerleme verisi olarak kabul edilmez; tek doğruluk kaynağı `DataStoreService` (`UpdateAsync`) kaydıdır.
2. **`DataStoreService` vs `MemoryStoreService` & `BindToClose`:**
   - **DataStore (Kalıcı Veri):** Bütçe sunucu başına `Base + numPlayers × Multiplier` ile ölçeklenir; `BindToClose` maks `~30 sn` pencerede çalışır. `120 sn` periyodik autosave + tek anahtarlı atomik `UpdateAsync` (kalıcı profil + aktif medeniyet + oturum kilidi aynı yazmada) bütçeyi en verimli biçimde kullanır.
   - **MemoryStore (Geçici Yönlendirme):** Deneyim genelinde `1.000 + 120 × CCU` RU/dk kotasıyla TTL bazlı geçici veriler içindir. W6'da erken dağıtık altyapı kurulmaz; gelecekte çok sunuculu `WorldRunId → ReservedServerId` keşfi gerektiğinde kullanılacaktır.
3. **Alternatif Değerlendirmesi (Tek Anahtar vs Çoklu Anahtar):**
   - *Seçilen (Tek Anahtar, Mantıksal Ayrım):* `persistentProfile` ve `activeCivilization` aynı `player_<userId>` kaydında tek `UpdateAsync` içinde atomik güncellenir. Merge veya Yeni Dünya geçişinde yarım kalma (profil artıp medeniyet sıfırlanmaması) riski sıfırlanır ve DataStore isteği 2× artmaz.
   - *Reddedilen (İki Ayrı DataStore Anahtarı):* Çift `UpdateAsync` gerektirir, kısmi hata kurtarma maliyeti ve bütçe tüketimi yüksektir; ölçülmüş boyut sınırı ihtiyacı (4 MB limitin çok altındayız) yokken gereksiz karmaşıklıktır.

---

## 5. Ortak Dünya Durumu vs Medeniyet Devamlılığı & Ekonomik Riskler

- **Ayrım:** W6, oyuncunun **medeniyet devamlılığını** (`ActiveCivilization`) ve **kalıcı profilini** (`PersistentProfile`) tam olarak korur; ancak fiziksel sunucudaki ortak dünya kaynak düğümlerinin (`SharedForest` 8 Ağaç, `SharedQuarry` 6 Kaya) anlık kalan kapasiteleri ve yenilenme sayaçları W6'da DataStore'a yazılmaz (her Heartbeat/tüketimde yazım yapılmaz).
- **Bilinen Ekonomik Açık (Kayıt Altında):** Fiziksel sunucu yeniden başladığında ortak bölgedeki tükenmiş düğümler tam kapasiteyle yeniden oluşabilir. Bu durum W6 kapsamında kabul edilen bir sınırlamadır; ileride ortak dünya snapshot'ı (`WorldRunId` dünya kaydı) veya sunucu bazlı soğuma politikasıyla ele alınacaktır.
- **Çevrim Dışı Ekonomi Sınırı:** Offline `Gold` kapalı kalır; `ALLOW_DEPLETABLE = false` korunur; offline `Food` kazancı yalnızca aynı `civilizationRunId` için tek kez (`lastOfflineRewardedAt` + `lastOfflineCivRunId`) verilir ve yeni medeniyete asla taşınmaz.

---

## 6. W5 Denge Notları (İlerideki Denge Fazı İçin)

- W5 60 sn baseline testinde savunmasız `MiningCamp` (`0` muhafız, `0` kule, `CampRaiderQuarry` aktif) **`59/60 sn`** üretim kesintisi (`0 Taş`) yaşarken, savunmalı `LumberCamp` (`+216 Odun`) üretime devam etti.
- **Gelecek Denge Çalışması Planı (W6 kapsamı dışında):**
  1. Aynı kaynak türü, aynı kamp seviyesi ve aynı işçi sayısıyla (örn. `2` işçili iki `MiningCamp`) kontrollü savunmalı vs savunmasız verim karşılaştırması.
  2. Dış dünyaya ilk kez çıkan yeni oyuncunun tamamen kilitlenmesini önlemek için başlangıç güvenli yarıçapı, yağmacı ilk temas gecikmesi veya erken uyarı değerlendirmesi.

---

## 7. M1 Merge Hazırlığı — Önerilen Geçiş API Sözleşmesi

Gelecekte M1 Merge işlemi ayrı bir paralel kayıt yolu açmak yerine W6'nın `WorldSessionService` + `PlayerStateService.CommitCivilizationTransition` hattını tek atomik `UpdateAsync` içinde kullanmalıdır:

```luau
-- Önerilen M1 Merge / WorldSession geçiş sözleşmesi:
type TransitionReason = "NewWorld" | "Resume" | "Recovery" | "Merge"

-- CommitCivilizationTransition(player, newCivPayload, transitionId, reason, profilePatch?)
-- Atomik UpdateAsync içinde:
--   1. sessionId == mySession ve oldRev <= myRev doğrula
--   2. oldData.lastTransitionId ~= transitionId doğrula (idempotent)
--   3. reason == "Merge" ise profilePatch (mergeCount += 1, permanentUnlocks) uygula
--   4. activeCivilization = newCivPayload (yeni civilizationRunId) yaz
--   5. saveRevision += 1, lastTransitionId = transitionId, lastTransitionReason = reason
```

Bu sayede `MergeCount` artışı ile yeni medeniyet başlangıcı tek atomik DataStore işleminde gerçekleşir ve asla yarım kalmaz.

---

## 8. W6.3 Geçiş Güvenliği Ek Notları (Cross-Server Handoff & `Unknown` Kurtarma)

1. **Teleport Sıralaması:** `WorldAdapter.prepareTarget` yalnızca ön hazırlık yapar ve **asla** `CommitCivilizationTransition` öncesinde `TeleportAsync` çağırmaz; gelecekteki sunucular arası devir (`handoffPlayer`) yalnızca DataStore commit doğrulandıktan sonra çağrılacaktır. M1 aynı sunucuda yerel medeniyet yenilemesi kullanır (`WorldRunId` sabit kalır, yalnızca `CivilizationRunId` yenilenir).
2. **`Committed | DefinitiveFailure | Unknown` Ayrımı:** Belirsiz DataStore zaman aşımında ekonomi kilitli kalır; `GetAsync` önbelleğini atlayan salt-okunur `UpdateAsync` (`VerifyAuthoritativeRecord`) ile yetkili kayıt (`saveRevision`, `lastTransitionId`, `mergeCount`, `civilizationRunId`) doğrulanır. İşlem gerçekten yazılmışsa yeni medeniyet senkronize edilip uygulanır; yazılmadığı kesinse eski oturum güvenle çözülür; doğrulama başarısızsa oturum kilitli kalır.
3. **Atomik Offline Food İşareti:** `LoadPlayer` içindeki `UpdateAsync` çağrısı offline Food ödülünü hesapladığı anda `lastOfflineRewardedAt` ve `lastOfflineCivRunId` alanlarını aynı atomik yazmada işaretler; autosave öncesi sunucu çökmesinde mükerrer offline Food alınamaz.
