# Idle Kingdoms — Teknik Bulgular ve Öncelikli Kusur Listesi (`TECHNICAL_FINDINGS.md`)

**Son Güncelleme:** 2026-12-13 (G9.2 + V0.5 R3.0–R3.3.1 + **R3.4 `A1/A2/A3` kapanışı, Cross-Server Session Fencing, 5 dk Rejoin & `RunR3VerifySuite`** offline/statik düzeyde tamamlandı; canlı Roblox Studio/DataStore doğrulamaları `RuntimeVerificationPending`, v8 üretim aktivasyonu `ProductionActivationBlocked` durumundadır).  
**Referans Commit:** `a8ab840` → **G9.2 Onarım Serisi (`581f3b1`, `9a661e0`, `f6921f5`, `3c322de`)** · **Yöntem:** Doğrudan kaynak kodu onarımı + Rojo derleme + statik denetim (`scratch/g9_repair_verify.py`).  
**Durum Sınıfları:** `Fixed (Kod Onarıldı — RuntimeVerificationPending)` | `Partial (Sınır Korunuyor)` | `Deferred (P3 / Düşük Risk)`  
**Öncelikler:** `P0` (Veri kaybı / çoğaltma / kritik güvenlik / temel ilerleme engeli) · `P1` (Önemli mekanik hatası veya eksik entegrasyon) · `P2` (Denge, bellek/kullanılabilirlik veya ikincil kusur) · `P3` (Gelecek iyileştirme).

---

## 1. Özet Tablo (G9.2 Sonrası Durum)

| FindingId | Tür | Öncelik | İlgili MechanicId | Durum (`G9.2`) | Başlık & Onarım Özeti |
|---|---|---|---|---|---|
| **F01** | **Kanıtlanmış Kod Kusuru** | **P0** | `MECH-037` | **Fixed · `RuntimeVerificationPending`** (`581f3b1`) | `WorldBossService` her spawn/respawn için GUID tabanlı `bossSpawnId` üretir; `rewardId = WorldBoss:<bossSpawnId>:<uid>`. |
| **F05** | **Mimari Risk & Boşluk** | **P0 / P1** | `MECH-031`, `MECH-032`, `MECH-037`, `MECH-038` | **Partial (Kod Koruması Eklendi) · `RuntimeVerificationPending`** (`581f3b1`) | `settlementInProgress` kilidi + `WorldSessionService.AddActiveActivityChecker` + `IsSaveInProgress` geçiş reddi + `AddOnSaveSucceededListener` (`ReconcilePendingRewards`) eklendi. **Ani sunucu çökme penceresi** mimari sınır olarak korunur (`ALLOW_ENCOUNTERS_IN_PROD`/`ALLOW_WORLD_BOSSES_IN_PROD = false`). |
| **F02** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-037`, `MECH-026`, `MECH-027` | **Fixed · `RuntimeVerificationPending`** (`9a661e0`) | Asker Dünya Bossu savaşı `CombatService` tek `attackTimer` + `"WorldBoss:<bossId>"` hedef hattına taşındı; `Stop`/`HoldPosition` ve kamp/bölge muhafızları korunur; normal mob ganimeti tetiklenmez. |
| **F03** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-035`, `MECH-026` | **Fixed · `RuntimeVerificationPending`** (`9a661e0`) | `CombatService.GetAssignedTerritoryGuardCount` aktif oturum + `not IsInsideAnyPlot` + fiziksel yarıçap (`flatDist <= guardRadius`) doğrular (`TerritoryService` güncellendi). |
| **F06** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-034`, `MECH-036`, `MECH-037`, `MECH-039` | **Fixed · `RuntimeVerificationPending`** (`f6921f5`) | `7/7` prod bayrağı `false`; `SocialService.SetPvPAllowedProvider(DuelService.IsPvPAllowed)` ile `SendDuelInvite`/`AcceptDuelInvite` ön-kapılı; `WorldBossService.Init` kapalıyken 3D model spawn etmez & `GetSummary` `boss = nil` döner. |
| **F08** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-001`, `MECH-012`, `MECH-026` | **Fixed · `RuntimeVerificationPending`** (`f6921f5`) | `KingService.SetPlayerFrozen` eklendi; `OnSessionLost` ve `TransitionUnknown` yalnızca ilgili oyuncunun tüm 10 servisini dondurur/temizler; diğer oyuncular etkilenmez. |
| **F09** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-001`, `MECH-036`, `MECH-037` | **Fixed · `RuntimeVerificationPending`** (`581f3b1`) | `PlayerStateService` ayrı `recentDuelIds` (`MAX_RECENT_DUEL_IDS = 32`) halkasına geçirildi; `RecordDuelResult` ekonomik `recentRewardIds` halkasını taşırıp bozamaz. |
| **F04** | **Kanıtlanmış Kod Kusuru** | **P2** | `MECH-017` | **Fixed · `RuntimeVerificationPending`** (`3c322de`) | `ProductionService` sınırsız `deliveredJobIds` yerine `MAX_DELIVERED_JOB_IDS = 64` FIFO halka + bina bazlı `lastDeliveredJobId`/`jobSeq` kullanır (`OutputPending` korunur; 24 sa AFK belleği `6075 KB → 7.5 KB`). |
| **F07** | **Kanıtlanmış Kod Kusuru** | **P2** | `MECH-037` | **Fixed · `RuntimeVerificationPending`** (`9a661e0`) | `WorldBossService.soldierAttackTimers` tablosu tamamen kaldırıldı (`F02` ile birleştirildi). |
| **F11** | **Kanıtlanmış Eksik Bağlantı** | **P2** | `MECH-016`, `MECH-038` | **Fixed · `RuntimeVerificationPending`** (`3c322de`) | `WorldSessionService.AddOnCivilizationChangedListener(TradeService.CleanupPlayer)` bağlandı; bayat `expectedSourceCivId` hâlâ dedup öncesi reddedilir. |
| **F12** | **Potansiyel Risk / Tutarsızlık** | **P2** | `MECH-022`, `MECH-031` | **Fixed · `RuntimeVerificationPending`** (`3c322de`) | `EquipItem`/`EquipKing` Encounter/Duel/güvenli-köy & hız sınırıyla sertleştirildi; `KingMoveInput` `requireSession` + `NaN`/`Inf` + `0.03s` hız sınırına alındı; koordinatlı Remote'larda sonlu sayı/`Vector3` doğrulaması eklendi. |
| **F10** | **Küçük Tutarsızlık** | **P3** | `MECH-024`, `MECH-025` | **Fixed (R3.0 Offline) · `RuntimeVerificationPending`** | `ContentCatalog.GetStarterCollection()` (14 öğe) tek kaynak yapıldı; `RNGService.InitPlayer`, `ProfileSanitizer.DefaultRNGData` ve `SanitizeRNGData`/`EnsureProfileDefaults` hizalandı (`StandardArcher`, `StandardMage`, `StandardArcherTower`, `StandardMageTower` dahil; nadir/bilinmeyen ID'ler korunur). |
| **R1-F01** | **Kanıtlanmış Kod Kusuru (R1 Denetimi)** | **P0 / P1** | `MECH-001`, `MECH-036` | **Fixed (R3.0 Offline) · `RuntimeVerificationPending`** | `CommitCivilizationTransition` RAM projeksiyonu dahil tüm profil yaşam döngüsü noktaları `ProfileSanitizer.CloneAndSanitizePersistentProfile` tek sözleşmesine bağlandı; `duelStats`, `arenaStats` ve `recentDuelIds` Merge/NewWorld sonrası RAM'de ve sonraki `SavePlayer`/reload'da korunur (ayrıntı: `docs/R1_CODE_AUDIT.md`). |
| **R3.1-F01** | **Kanıtlanmış Kod Kusuru (R3.1 Denetimi)** | **P0** | `MECH-001`, `MECH-038` | **Fixed (R3.1.1 Offline `9130e40`) · `RuntimeVerificationPending`** | `SchemaV8.quarantineField` boyut aşımında artık sessizce veri düşürmez (`QuarantineLimitExceeded` fail-closed + `diag.blockedFields`); çakışan karantina anahtarı reddedilir (`QuarantineKeyCollision`); önceden `truncated = true` kayıtlar `ValidateRecord`/`NormalizeRecord` tarafından reddedilir. |
| **R3.1-F02** | **Kanıtlanmış Kod Kusuru (R3.1 Denetimi)** | **P0** | `MECH-001`, `MECH-038` | **Fixed (R3.1.1 Offline `9130e40`) · `RuntimeVerificationPending`** | `SchemaV8.NormalizeRecord` eksik zorunlu bölüm (`profile`/`kingdom`/`operations`/`legacyMeta`) veya kritik alanlarda (`collection`, `shards`, `resources`, `buildings`, `keepLevel`, `generation`, `saveRevision`) fail-closed döner; bozuk kayıt sıfır oyuncuya çevrilmez. |
| **R3.1-F03** | **Kanıtlanmış Kod Kusuru (R3.1 Denetimi)** | **P1** | `MECH-001`, `MECH-038` | **Fixed (R3.1.1 Offline `9130e40`) · `RuntimeVerificationPending`** | `captureUnknownSubkeys` tüm 17 iç içe alt tabloda (koleksiyon girdileri, `pity`, `royalSpinEntitlements`, `dungeon`, `duelStats`, `arenaStats`, `daily`, `legacyEntitlements`, `wall`, `offlineSnapshot`, `marketQuota`, `pendingRewards`, `sessionFence`, `legacyMeta`, `quarantineReport`) bilinmeyen anahtarları yeniden kurulum öncesinde kayıpsız karantinaya alır. |
| **R3.1-F04** | **Kanıtlanmış Kod Kusuru (R3.1 Denetimi)** | **P1** | `MECH-001`, `MECH-038` | **Fixed (R3.1.1 Offline `9130e40`) · `RuntimeVerificationPending`** | `validatePendingRewardEntry` `remaining` içinde `items`'ta bulunmayan hakları (`REMAINING_UNDECLARED_GRANT`), `collectionIds`/`entitlements` aşımını, `normal`/`paid` arası mükerrer `rewardId`'yi (`DUPLICATE_REWARD_ID`) ve uyumsuz `deliveryState`'i (`DELIVERY_STATE_MISMATCH`) reddeder; `ProtectedMigrationCompensation` 50 normal kotasından muaftır. |
| **R3.2-F01** | **Kanıtlanmış Kod Kusuru (R3.2 Denetimi)** | **P0** | `MECH-001`, `MECH-038` | **Fixed (R3.2.1 Offline) · `RuntimeVerificationPending`** | `SchemaV8Migration` özyinelemeli yaprak-yol muhasebesine (`collectAllLeafPaths` + kaçışlı çakışmasız yollar + alt ağaç `deepEquals` kanıtı) geçirildi; parent işaretlemesi artık çocuk alan kaybını gizleyemez. |
| **R3.2-F02** | **Kanıtlanmış Kod Kusuru (R3.2 Denetimi)** | **P1** | `MECH-001`, `MECH-026`, `MECH-038` | **Fixed (R3.2.1 Offline) · `RuntimeVerificationPending`** | `SoldierCombat.Serialize` `autoEnabled` ve işçi `targetResourceId` korunur; geçersiz bina/asker tanımları sessizce `House`/`Infantry`'ye çevrilmez; seyrek veya karışık anahtarlı diziler (`validateDenseArray`) fail-closed reddedilir; varlık alt bilinmeyen alanları kayıpsız karantinaya alınır. |
| **R3.2-F03** | **Kanıtlanmış Kod Kusuru (R3.2 Denetimi)** | **P0 / P1** | `MECH-001`, `MECH-038` | **Fixed (R3.2.1 Offline) · `RuntimeVerificationPending`** | Geçerli v7 profile-only kayıt (`SessionLockStore` NewPlayer) ile eksik/bozuk v7 kayıt (`MissingMandatoryProfile`, `IncompleteOrCorruptProfile`, `MissingCriticalResources`) ayrıldı; bilinmeyen tarif veya belirsiz üretim işi (`UnknownProductionRecipe`, `AmbiguousConsumedInputs`, `AmbiguousProductionDelivery`, `ConflictingProductionJobId`) migrasyonu bloke eder. |
| **R3.2-F04** | **Kanıtlanmış Kod Kusuru (R3.2 Denetimi)** | **P1** | `MECH-001`, `MECH-038` | **Fixed (R3.2.1 Offline) · `RuntimeVerificationPending`** | `ValidateMigrationResult` artık yalnız manifesto/checksum'a güvenmez; kaynak ve hedef kayıt üzerinden `mergeCount`, `kingLevel/XP`, `shards`, normal kaynaklar, `IronOre` dönüşümü, smelter/skill/üretim tazminatları, koleksiyon, duel/arena, işlem kimlikleri, bina/NPC/`autoEnabled` ve korunan alt ağaçları bağımsız doğrular (FNV-1a checksum kriptografik garanti değildir). |
| **R3.3-F01** | **Kanıtlanmış Kod Kusuru (R3.3-A Denetimi)** | **P0** | `MECH-001`, `MECH-038` | **Fixed (R3.3 Offline) · `RuntimeVerificationPending`** | Aktif v7 `SessionLockStore.SavePlayer` ve `ReleaseSessionLockOnly` fonksiyonlarına `oldData.schemaVersion > SCHEMA_VERSION` koruması eklendi; eski v7 sunucusu gelecekteki Schema v8 kaydının üzerine yazamaz. |
| **R3.3.1-A..E** | **Kanıtlanmış Güvenlik Sertleştirmeleri (R3.3.1 Denetimi)** | **P0 / P1** | `MECH-001`, `MECH-031`, `MECH-036`, `MECH-038` | **Fixed (R3.3.1 Offline) · `RuntimeVerificationPending`** | Intent tür/içerik doğrulaması + çapraz defter çakışma & kapasite rezervasyonu (A); güvensiz `CompactReceipts` devre dışı + aktif arşivde `epoch == nil` reddi (B); fail-closed `Unknown`, önbellek atlayan salt-okunur `UpdateAsync` uzlaştırma ve zorunlu RAM senkronizasyon kapısı (C); zorunlu session/revision/generation/lock-expiry fencing + snapshot izin listesi (D); `SchemaV8` eşlikli `SplitOnMerge` + orijinal `items` koruması + `storageCaps` kısmi claim + ledger-dolu claim koruması + `pendingIntents` varken Merge bloğu (E). |
| **R3.3.1-TD01** | **Açık Teknik Borç (Receipt Retention & Claim Büyümesi)** | **P1 (Üretim Aktivasyon Engeli)** | `MECH-001`, `MECH-038` | **Open (`ProductionActivationBlocked`)** | `CompactReceipts` güvenli harici arşiv olmadan devre dışı bırakıldı (`rewardReceipts=200`, `duelReceipts=200`, `purchaseReceipts=500`). R3.4-A1 ile claim makbuzları intent rezervasyonunu bozamaz; ancak claim makbuzları silinmediğinden çok sık mikro kısmi claim'ler uzun vadede defteri büyütebilir — üretim öncesi harici arşiv / retention tasarımı zorunludur. |
| **R3.4-A1..A3** | **Kanıtlanmış Güvenlik Kapanışları (R3.4 Denetimi)** | **P0 / P1** | `MECH-001`, `MECH-038` | **Fixed (R3.4 Offline) · `RuntimeVerificationPending`** | **A1:** `countGrantReceiptsInRewardLedger` claim makbuzlarını `rewardReceiptCap` hesabından ayırır, eşleşen intent yerleşimini bloke etmez, `ClaimPendingReward` intent ID çakışmasını reddeder. **A2:** `SavePlayer`/`ExitSave` uzlaştırması yalnızca `lastSaveOperationId` veya değişmemiş `minExpectedRevision` kanıtını kabul eder (`SaveOutcomeIndeterminate` → `Unknown`). **A3:** `ReconcileOperation` tek-kullanımlık bağlamsal `proofToken` üretir; `CompleteRamReconciliation` kanıtsız/tekrarlı/uyuşmaz çağrıları reddeder. |
| **F05 (R3.3.1 Durumu)** | **Mimari Risk & Boşluk** | **P0 / P1** | `MECH-031`, `MECH-032`, `MECH-037`, `MECH-038` | **Partial (R3.3.1 İzole Çekirdek Sertleştirildi — W1–W5 Offline Çözüldü, W6 Sınırı Korunuyor) · `RuntimeVerificationPending`** | İzole `DurableSettlement.luau` R3.3.1 ile sertleştirildi; aktif v7 runtime'a R3.4'te bağlanacak. **W6 (olay tamamlama → ilk DataStore yazımı öncesi ani çökme)** Roblox tek-anahtarlı DataStore sınırı nedeniyle açık kalır (`9/9` prod bayrağı `false`). |

*(G9.2 + V0.5 R3.0–R3.3 Özeti: G9.2'de 10 Fixed + 1 Partial [`F05`]; R3.0–R3.3'te `F10`, `R1-F01`, `R3.1-F01..F04`, `R3.2-F01..F04` ve `R3.3-F01` kod düzeyinde onarılıp offline Lune testlerle doğrulandı. **`F05` W6 ani sunucu çökme penceresi hâlâ açık** ve tüm canlı Studio/DataStore doğrulamaları `RuntimeVerificationPending` durumundadır.)*

---

## 2. Detaylı Bulgular

### `F01` — Dünya Bossu `rewardId` Sunucular Arası Çakışma *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-037`
- **Kanıt:** `WorldBossService.Init()` her sunucu başlangıcında `spawnGen = 1` atar (`L299`). `settleSinglePlayerBossReward` ödül kimliğini yalnızca `bossId`, `spawnGen` ve `uid` ile üretir (`L408`: `string.format("WorldBoss_%s_G%d_U%d", bossId, spawnGen, uid)`). Bu kimlik `PlayerStateService.RecordProcessedRewardId` ile kalıcı DataStore `PersistentProfile.recentRewardIds` listesine yazılır.
- **Dosya & Satır:** `src/ServerScriptService/Services/WorldBossService.luau` (`L299`, `L408–411`, `L715`) · `PlayerStateService.luau` (`L603`)
- **Gerçek Etki:** Sunucu A'da ilk `StoneGolem`'i kesen oyuncu (`WorldBoss_StoneGolem_G1_U<uid>`) daha sonra Sunucu B'ye geçip oradaki ilk `StoneGolem`'i kestiğinde `isRewardAlreadyProcessed == true` döner ve **oyuncunun hak ettiği yeni boss ödülü yanlışlıkla reddedilir**.
- **Öncelik:** **P0** (Temel ödül kaybı / yanlış pozitif dedup).
- **Önerilen Çözüm:** Her boss spawn ve respawn anında sunucuda benzersiz `bossSpawnId = HttpService:GenerateGUID(false)` (veya `WorldRunId` + `spawnGen`) üretip `rewardId = string.format("WorldBoss_%s_%s_U%d", bossId, boss.bossSpawnId, uid)` kullanmak.
- **Tahmini Karmaşıklık:** Düşük (10–15 satır).
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** İki farklı `WorldBossService` nesli / simüle sunucu geçişiyle aynı oyuncunun her iki boss ölümünden ayrı ödül alabildiği ve aynı ölümde mükerrer talebin reddedildiği Studio testi.

### `F02` — Dünya Bossu Asker Savaş Zamanlaması & Emir İhlali *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-037`, `MECH-026`, `MECH-027`
- **Kanıt:** `WorldBossService.stepWorldBoss` (`L734–765`) tüm aktif oyuncuların tüm yaşayan askerlerini (`CombatService.GetLivingSoldiersForPlayer(uid)`) tarar ve yalnızca `not IsInsideAnyPlot(s.pos)` ile `dist <= s.range + 1.0` kontrol ederek kendi ayrı `soldierAttackTimers[s.id]` haritasıyla `DamageBoss` çağırır. `s.state`, `s.autoEnabled`, `s.activeOrder`, `s.assignedGuardCampId`, `s.assignedTerritoryId` ve `s.attackTimer` hiç kontrol edilmez.
- **Dosya & Satır:** `src/ServerScriptService/Services/WorldBossService.luau` (`L67`, `L733–765`) · `CombatService.luau` (`L2789–2797`)
- **Gerçek Etki:**
  1. Aynı asker `CombatService` döngüsünde normal moba vururken aynı anda `WorldBossService` timer'ıyla bossa vurup **çift saldırı / çift DPS** yapabilir.
  2. `HoldPosition`, `Stop` ve `ReturningHome` manuel RTS emirleri ihlal edilir.
  3. Kamp veya bölge muhafızı olarak atanmış askerler istemeden boss savaşına karışabilir.
  4. Boss savaşına açıkça atanmamış/yakından geçen askerler otomatik saldırır.
- **Öncelik:** **P1** (Önemli savaş/RTS bütünlüğü hatası).
- **Önerilen Çözüm:** Askerlerin dünya bossu angajmanını `CombatService` içindeki tek saldırı durumu/timer'ı üzerinden (`targetId == "WorldBoss:StoneGolem"` veya `s.state == "AttackingWorldBoss"`) yürütmek; `HoldPosition`/`Stop`/`ReturningHome`/kamp & bölge muhafızlarını hariç tutmak; `soldierAttackTimers` kopyasını kaldırmak.
- **Tahmini Karmaşıklık:** Orta.
- **Bağımlılıklar:** `CombatService`, `WorldBossService`.
- **Gerekli Doğrulama:** `HoldPosition`, `Stop`, kamp muhafızı, normal mob + boss yakınlığı ve tekil saldırı aralığı Studio testleri.

### `F03` — Bölge Muhafızı Fiziksel Konum Eksikliği *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-035`, `MECH-026`
- **Kanıt:** `CombatService.GetAssignedTerritoryGuardCount(userId, territoryId)` (`L2617–2629`) yalnızca `s.hp > 0 and s.assignedTerritoryId == territoryId and s.assignedGuardCampId == nil` koşulunu kontrol eder; askerin bölge merkezine uzaklığını veya güvenli köyde olup olmadığını doğrulamaz.
- **Dosya & Satır:** `src/ServerScriptService/Services/CombatService.luau` (`L2617–2629`) · `TerritoryService.luau` (`L432`)
- **Gerçek Etki:** Oyuncu bir bölgeyi fethettikten sonra atanmış muhafızına RTS `Move` veya `Return` emri verip güvenli köy plot'una çekerse `assignedTerritoryId` kalır, asker ölümsüz güvenli bölgede dururken `GetAssignedTerritoryGuardCount == 1` döner ve **30 saniyelik terk edilme süresi asla başlamaz**.
- **Öncelik:** **P1** (Sömürülebilir fetih kuralı açığı).
- **Önerilen Çözüm:** `GetAssignedTerritoryGuardCount(userId, territoryId, centerPos, maxDistance)` imzasına mesafe (`flatDist <= maxDistance`, örn. `CaptureRadius` veya `GUARD_RADIUS`) ve `not ResourceService.IsInsideAnyPlot(s.pos)` zorunluluğu eklemek (yoldaki `MovingToGuard` askerlerine kısa bir varış toleransı veya yalnızca bölge alanındayken sayım politikasını belgelemek).
- **Tahmini Karmaşıklık:** Düşük.
- **Bağımlılıklar:** `CombatService`, `TerritoryService`.
- **Gerekli Doğrulama:** Bölge muhafızı RTS `Move`/`Return` ile uzaklaştırıldığında 30 sn terk edilme sayacının başladığını doğrulayan Studio testi.

### `F04` — `ProductionService.deliveredJobIds` Sınırsız Bellek Büyümesi *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-017`
- **Kanıt:** `deliveredJobIds[userId][jobId] = true` (`L39`, `L75–82`) her tamamlanan eritme döngüsünde yeni GUID ekler, yalnızca `InitPlayer`/`CleanupPlayer` sırasında temizlenir.
- **Dosya & Satır:** `src/ServerScriptService/Services/ProductionService.luau` (`L39`, `L70–82`)
- **Gerçek Etki:** 4 gelişmiş `IronSmelter` (`36` döngü/dk) ile 8 saatlik AFK oturumunda oyuncu başına `~17.280` GUID string'i bellekte birikir.
- **Öncelik:** **P2** (Uzun oturum bellek büyümesi).
- **Önerilen Çözüm:** `RNGService`/`TradeService` kalıbındaki gibi sınırlı FIFO halka (`MAX_DELIVERED_JOB_IDS = 64`) uygulamak; yalnızca en son aktif/yeniden denenen işlerin tekrar teslimi engellenirken bellek O(1) sabit kalır.
- **Tahmini Karmaşıklık:** Düşük.
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** 100 ardışık üretim döngüsü sonrası tablo boyutunun `<= 64` kaldığını ve aktif `OutputPending` tekrar tesliminin hâlâ reddedildiğini doğrulayan test.

### `F05` — G6.4 Encounter & G8.3 WorldBoss Ödül Kalıcılığı Sınırları *(Kanıtlanmış Mimari Risk & Boşluk)*
- **İlgili MechanicId:** `MECH-031`, `MECH-032`, `MECH-037`, `MECH-038`
- **Kanıt:**
  - **Gerçekte sağlananlar:** Ön doğrulama, kısmi hatada tek-oyuncu atomik bellek geri alması (`RestoreWalletSnapshot`, `RestorePersistentProfileSnapshot`, `RollbackLootAndShards`), deterministik ön-çekilişli ganimet (`EncounterService:L339–346`), `SavePlayer` + `VerifyAuthoritativeRecord` doğrulaması (`EncounterService:L153–174`, `WorldBossService:L374–393`), dürüst `persistenceUncertain = true` bildirimi.
  - **Gerçekte sağlanamayanlar / Boşluklar:**
    1. *Sunucu çökme penceresi:* `SavePlayer` (`UpdateAsync`) dönmeden önce ani sunucu çökmesinde bellekte verilen ödül ile DataStore arasında dar tutarsızlık penceresi kalır (bilinen ve belgelenen sınır).
    2. *Pending ödül yeniden deneme (retry) politikası eksik:* `pendingPersistRewardIds` tekrar vermeyi engeller ancak belirsiz kalan kaydı otomatik yeniden kaydetme/uzlaştırma mekanizması yoktur; oyuncu 120 sn autosave'den önce düşer ve çıkış kaydı da başarısız olursa ödül kalıcılaşmaz.
    3. *WorldBoss ödül kaydı vs Merge/NewWorld yarışı:* `WorldBossService.DamageBoss` → `distributeBossDeathRewards` → `SavePlayer` yield ederken `WorldSessionService` aktif bir WorldBoss ödül yerleşimi kilidi kontrol etmez (`WorldSessionService.AddActiveActivityChecker` yalnızca Encounter ve Duel için bağlı).
    4. *Disconnect anında `SavePlayer`:* `WorldBossService` ödül dağıtımı sırasında oyuncu ayrılırsa `saveInProgress` kilidi bekler ama `CleanupPlayer` bellekteki state'i temizler.
- **Dosya & Satır:** `EncounterService.luau` (`L153–174`, `L253`, `L407`), `WorldBossService.luau` (`L374–393`, `L461`, `L533–560`), `WorldSessionService.luau` (`L317–325`)
- **Gerçek Etki:** Üretim bayrakları açılmadan önce giderilmezse nadir DataStore kesintilerinde veya eşzamanlı Merge sırasında ödül kaybı / tutarsızlık oluşabilir.
- **Öncelik:** **P0 / P1** *(üretim bayrakları kapalı olduğundan mevcut durumda canlı etki yok; bayraklar açılmadan önce çözülmeli)*.
- **Önerilen Çözüm:** (a) WorldBoss ödül yerleşimi süresince oyuncu bazlı kısa `settlementInProgress` kilidi ekleyip `WorldSessionService.AddActiveActivityChecker`'a bağlamak; (b) `pendingPersistRewardIds` varken bir sonraki başarılı `SavePlayer` sonrası pending işaretini temizleyen basit uzlaştırma döngüsü eklemek; (c) ani çökme sınırını üretim açılım kararı öncesinde açık risk olarak tutmaya devam etmek.
- **Tahmini Karmaşıklık:** Orta.
- **Bağımlılıklar:** `F01`, `F09`.
- **Gerekli Doğrulama:** Enjekte `SaveError` / `SaveTimeout` + `VerifyAuthoritativeRecord` + eşzamanlı `RequestMerge` Studio testi.

### `F06` — Üretim Güvenlik Bayrakları Uygulama Denetimi (`7/7` Tanımlı, `2` Sınırlı Sızıntı) *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-034`, `MECH-036`, `MECH-037`, `MECH-039`
- **Kanıt (`Config.luau:L365–375`):** 7 bayrağın tamamı `false` tanımlıdır: `ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_PVP_IN_PROD`, `ALLOW_WORLD_BOSSES_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS`.
  - **Tam korunanlar:** `NewWorld`, `Merge`, `Encounter`, `ArcherTower`, `STUDIO_TEST_UNLOCK_BYPASS` tüm sunucu giriş noktalarında doğru engelleniyor.
  - **Tespit edilen 2 sızıntı:**
    - **`F06-A` (`SocialService.luau:L302`, `Bootstrap.server.luau:L1095`):** `SendDuelInvite` `DuelService.IsPvPAllowed()` kontrolü yapmıyor! Üretimde (`ALLOW_PVP_IN_PROD = false`) oyuncular yine düello daveti gönderebilir; hata yalnızca alıcı `Accept` bastığında `DuelService.CreateFromAcceptedInvite:L370`'te ortaya çıkar (gerçek PvP başlamaz ama bozuk UX + gereksiz davet kaydı oluşur).
    - **`F06-B` (`WorldBossService.luau:L277–314`, `Bootstrap.server.luau:L196`):** `WorldBossService.Init()` üretim bayrağı `false` iken bile güney koridorda 3D `StoneGolem` modelini ve can barını oluşturur (`DamageBoss` ve `stepWorldBoss` kapalı olduğundan hasar/ödül sızıntısı yoktur, ancak oyuncular vurulamayan bir boss görür).
- **Öncelik:** **P1** (`F06-A` ön-kapı) / **P2** (`F06-B` görsel sızıntı).
- **Önerilen Çözüm:** `SocialService.SetPvPAllowedProvider(DuelService.IsPvPAllowed)` ile `SendDuelInvite` başında reddetmek; `WorldBossService.Init()` içinde `not IsWorldBossesAllowed()` ise 3D boss modelini spawn etmemek.
- **Tahmini Karmaşıklık:** Düşük.
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** `SetForceProdGateForTest(true)` altında `SendDuelInvite` reddi ve `WorldBoss` görsel gizliliği testi.

### `F07` — `WorldBossService.soldierAttackTimers` Bellek Temizliği Eksikliği *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-037`
- **Kanıt:** `WorldBossService.luau:L67, L747–761` `soldierAttackTimers[s.id]` ekler; `CleanupPlayer:L967–972` bu tabloyu temizlemez ve ölen asker kimlikleri hiç silinmez.
- **Dosya & Satır:** `src/ServerScriptService/Services/WorldBossService.luau` (`L67`, `L747–761`, `L967–972`)
- **Gerçek Etki:** Uzun ömürlü sunucularda eski asker kimlikleri birikir.
- **Öncelik:** **P2** (`F02` çözülürken `soldierAttackTimers` tamamen kaldırıldığında otomatik giderilir).
- **Önerilen Çözüm:** `F02` kapsamında `soldierAttackTimers` tablosunu kaldırıp `CombatService` asker timer'ını kullanmak.
- **Tahmini Karmaşıklık:** Düşük (F02 ile birlikte).
- **Bağımlılıklar:** `F02`.
- **Gerekli Doğrulama:** Asker ölümü ve oyuncu ayrılması sonrası artık timer kalmadığı kontrolü.

### `F08` — `OnSessionLost` Sırasında `UnitService`/`CombatService` Dondurulmaması *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-001`, `MECH-012`, `MECH-026`
- **Kanıt:** `Bootstrap.server.luau:L486–505` `OnSessionLost` içinde `EconomyService.LockPlayer` çağırır fakat `UnitService.SetPlayerFrozen(player, true)` ve `CombatService.SetPlayerFrozen(player, true)` çağırmaz.
- **Dosya & Satır:** `src/ServerScriptService/Bootstrap.server.luau` (`L486–505`) · `UnitService.luau` (`L451–480`)
- **Gerçek Etki:** `SessionLost` sonrası 2 saniyelik kick penceresinde (veya Studio'da kick yokken) kaybedilmiş oturumun işçileri ortak dünyadaki doğal kaynakları tüketmeye devam edebilir (`EconomyService` kilitli olduğundan kaynak kazanamaz ama ortak ağacı tüketir!).
- **Öncelik:** **P1** (Oturum kaybında ortak kaynak sızıntısı).
- **Önerilen Çözüm:** `OnSessionLost` başına `UnitService.SetPlayerFrozen(player, true)` ve `CombatService.SetPlayerFrozen(player, true)` eklemek.
- **Tahmini Karmaşıklık:** Çok düşük (2 satır).
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** `SessionLost` tetiklendiğinde işçilerin kaynak tüketemediği Studio testi.

### `F09` — Paylaşılan `32`'lik `recentRewardIds` Halkasının Düello Sonuçlarıyla Taşması *(Kanıtlanmış Kod Kusuru)*
- **İlgili MechanicId:** `MECH-001`, `MECH-036`, `MECH-037`
- **Kanıt:** `PlayerStateService.RecordDuelResult` (`L517–533`) `DuelResult:<duelRunId>` anahtarını Encounter ve WorldBoss ödülleriyle aynı `MAX_RECENT_REWARD_IDS = 32` halkasına (`L67`) yazar.
- **Dosya & Satır:** `src/ServerScriptService/Services/PlayerStateService.luau` (`L67`, `L517–535`, `L603–625`)
- **Gerçek Etki:** Oyuncu arka arkaya 32 düello yaparsa önceki Encounter/WorldBoss ödül dedup kayıtları halkadan düşer.
- **Öncelik:** **P1** (Dedup izolasyon zafiyeti).
- **Önerilen Çözüm:** `DuelResult` tekilleştirmesini ayrı bir `recentDuelIds` (veya yalnızca bellek içi + `DuelRun.ResultRecorded` + ayrı küçük kalıcı halka) alanında tutmak ve `recentRewardIds` yalnızca ekonomik/kalıcı ödüllere ayırmak.
- **Tahmini Karmaşıklık:** Düşük.
- **Bağımlılıklar:** `F05`.
- **Gerekli Doğrulama:** 35 düello sonrası Encounter/WorldBoss `rewardId` kaydının hâlâ korunduğu Studio testi.

### `F10` — `PlayerStateService.ensureProfileDefaults` M2/M3 Standart Koleksiyon Eksikliği *(Kanıtlanmış Küçük Tutarsızlık)*
- **İlgili MechanicId:** `MECH-024`, `MECH-025`
- **Kanıt:** `defaultRNGData()` (`L162–185`) ve `RNGService.InitPlayer` (`L215–227`) `StandardArcher`, `StandardMage`, `StandardArcherTower`, `StandardMageTower` içerirken `ensureProfileDefaults()` (`L218–227`) bunları yazmaz.
- **Dosya & Satır:** `src/ServerScriptService/Services/PlayerStateService.luau` (`L218–227`)
- **Gerçek Etki:** Canlı oyunda `RNGService.InitPlayer` telafi eder; yalnızca `MigrateSavePreview` çıktısında tutarsızlık yaratır.
- **Öncelik:** **P3**.
- **Önerilen Çözüm:** `ensureProfileDefaults` içinde aynı 4 standart anahtarı eklemek (veya `ContentCatalog`'dan dinamik okumak).
- **Tahmini Karmaşıklık:** Çok düşük.
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** `MigrateSavePreview` birim kontrolü.
- **R3.0 Durum Notu (2026-12-09):** `ContentCatalog.GetStarterCollection()` ile 14 başlangıç koleksiyon öğesi tek kaynak haline getirildi; `RNGService.InitPlayer`, `ProfileSanitizer.DefaultRNGData` ve `ProfileSanitizer.SanitizeRNGData`/`EnsureProfileDefaults` bu kaynağı kullanır. Offline Lune testlerinde (`persistence_unit_tests.luau` + `schema_v1_v7_fixture_tests.luau`) doğrulandı; canlı Roblox Studio doğrulaması `RuntimeVerificationPending`.

### `F11` — Medeniyet Geçişinde `TradeService.CleanupPlayer` Eksikliği *(Kanıtlanmış Eksik Bağlantı)*
- **İlgili MechanicId:** `MECH-016`, `MECH-038`
- **Kanıt:** `WorldSessionService.resetLocalGameplayToNewCivilization` (`L226–265`) `ProductionService`, `PassiveIncomeService` vb. temizler ama `TradeService.CleanupPlayer(player)` çağırmaz (`TradeService` dedup anahtarı `civRunId` içerdiğinden çakışma olmaz, ancak eski medeniyet anahtarları bellekte kalır).
- **Dosya & Satır:** `src/ServerScriptService/Services/WorldSessionService.luau` (`L226–265`) · `Bootstrap.server.luau`
- **Gerçek Etki:** Düşük (en fazla 64 anahtarlık küçük RAM artığı).
- **Öncelik:** **P2**.
- **Önerilen Çözüm:** `WorldSessionService.AddOnCivilizationChangedListener(TradeService.CleanupPlayer)` bağlamak.
- **Tahmini Karmaşıklık:** Çok düşük (1 satır).
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** `NewWorld` sonrası `TradeService` dedup haritasının sıfırlandığı kontrol.

### `F12` — `EquipItem` Güvenli Köy Kısıtı ve `KingMoveInput` Ek Oturum Kontrolleri *(Potansiyel Risk)*
- **İlgili MechanicId:** `MECH-022`, `MECH-028`, `MECH-039`
- **Kanıt:** `Bootstrap.server.luau:L925` `EquipKing` için `IsKingInSafeVillage` kontrolü yapar; `EquipItem` (`L962`) yapmaz (ancak `RefreshStats` can doldurmaz). `KingMoveInput` (`L976`) `IsSessionActive` kontrol eder, `IsInitialized`/`IsTransitionUnknown` kontrol etmez.
- **Dosya & Satır:** `src/ServerScriptService/Bootstrap.server.luau` (`L962–979`)
- **Gerçek Etki:** Zindan ortasında silah/zırh değiştirilebilir; `TransitionUnknown` sırasında Kral pozisyon girdisi işlenebilir (`KingService` zaten `sessionValidator` kullanıyor, ancak RemoteEvent kapısı sıkılaştırılmalıdır).
- **Öncelik:** **P2**.
- **Önerilen Çözüm:** `EquipItem` için Encounter dışı / güvenli köy politikasını netleştirmek; `KingMoveInput`'ta `requireSession(player)` veya `IsInitialized + not IsTransitionUnknown` kontrolü eklemek.
- **Tahmini Karmaşıklık:** Çok düşük.
- **Bağımlılıklar:** Yok.
- **Gerekli Doğrulama:** `TransitionUnknown` altında `KingMoveInput` reddi testi.

---

## R3.4 & R4 Teknik Bulgular ve Üretim Aktivasyon Backlog'u (2026-12-13)

### `R3.4-F01` — `LoadAndMigratePlayer` Intent Kurtarma Başarısızlığında `Committed` Dönüşü (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau` (`LoadAndMigratePlayer`)
- **Sorun:** `RecoverPendingIntents` sonucu `haltedOnUnknown == true` veya `#recov.failed > 0` olduğunda ya da kurtarma sonrası RAM senkronizasyonu başarısız olduğunda `LoadAndMigratePlayer` yine de `Committed` döndürebiliyordu.
- **Düzeltme (R4):** `recov.haltedOnUnknown` durumunda `Unknown`, `#recov.failed > 0` durumunda `DefinitiveFailure`, kurtarma sonrası cache-bypassing RAM okuması başarısızsa `coordinator:SetUnknownState(...)` + `Unknown` döndürülerek fail-closed kapandı.
- **Doğrulama:** `tests/offline/r4_progression_merge_tests.luau` (`R34_F01_recovery_unknown_blocks_committed_load` PASS). Canlı DataStore doğrulaması `RuntimeVerificationPending`.

### `R3.4-F02` — `CompleteRamReconciliation` İsteğe Bağlı `expectedContext` Alanı (AÇIK BACKLOG — Üretim Aktivasyonu Öncesi)
- **Konum:** `src/ServerScriptService/Services/Persistence/DurableSettlement.luau` (`CompleteRamReconciliation`)
- **Risk:** `expectedContext` (`sessionId`, `generation`, `revision`) şu an isteğe bağlıdır; v8 üretim aktivasyonu öncesinde çağıran tüm canlı servislerin bağlamı zorunlu geçmesi için sıkılaştırılmalıdır.
- **Durum:** `ProductionActivationBlocked` backlog maddesi.

### `R3.4-CAVEAT` — `RunR3VerifySuite` In-Memory Adaptör Sınırı
- **Konum:** `src/ServerScriptService/Services/R3StudioVerifySuite.luau`
- **Sınır:** `RunR3VerifySuite` mevcut v7 canlı DataStore'a yanlışlıkla v8 yazmamak için izole **in-memory** adaptör kullanır. Bu nedenle gerçek Roblox DataStore eşzamanlılık, throttling, ağ zaman aşımı ve çok sunuculu çakışma doğrulaması **değildir**. Gerçek izole DataStore (`IdleKingdoms_Studio_V1`) canlı testleri `RuntimeVerificationPending` olarak kalır.

### Korunan Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`)
- **`F05` W6:** Olay tamamlama → ilk dayanıklı DataStore yazımı arasındaki ani sunucu çökmesi penceresi (tek-anahtarlı DataStore mimari sınırı).
- **`R3.3.1-TD01`:** Uzun vadeli güvenli harici receipt arşivleme çözümü olmadan `CompactReceipts` devre dışıdır.
- **`U01` Geçici Denge:** `ProgressionConfigV05.luau` içindeki Kale tavanları (`5/10/15/20`), Merge Altın bedelleri (`10k/25k/60k`) ve Kale maliyetleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlidir; kullanıcı onayı olmadan üretimde açılamaz.

---

## R5 Güvenlik Düzeltmeleri (R4 Bulguları G1–G3) & Ekonomi Aktivasyon Engelleri (2026-12-13)

### `R4-G1` — Kale Yükseltme Makbuz Çakışması ve İçerik Doğrulaması (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Progression/KingdomMergeService.luau` (`StartKeepUpgrade`, `CompleteKeepUpgradeJob`)
- **Düzeltme:** 3 makbuz defteri (`rewardReceipts`, `duelReceipts`, `purchaseReceipts`) ve `pendingIntents` çapraz çakışma kontrolü, deterministik içerik parmak izi (`fingerprint`), ortak `EconomyLedgerService.TrySpend` harcaması, duplicate çağrısında yetkili kayıt dönüşü ve belirsiz adaptör hatasında zorunlu `coordinator:SetUnknownState` eklendi (`G1_*` testleri PASS).

### `R4-G2` — Merge Sonrası RAM/Dünya Rebuild Hatasında Erken `RecordSyncedState` (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Progression/KingdomMergeService.luau` (`CommitPersistentMerge`)
- **Düzeltme:** `activeConflictChecker` koordinatör kritik bölgesine taşındı; `RecordSyncedState` yalnız dış dünya adaptörü ve `onPostCommitRebuild` başarıyla bittikten sonra çağrılır. Hata durumunda DataStore geri alınmaz, `coordinator:SetUnknownState` ile çakışabilecek mutasyonlar kilitlenir (`G2_*` testi PASS).

### `R4-G3` — Canlı Kale Yükseltmesi Tamamlama İçin R6 İnşaat Doğrulama Kapısı (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Progression/KingdomMergeService.luau` (`CompleteKeepUpgradeJob`)
- **Düzeltme:** `ENABLED_IN_PRODUCTION == true` iken `job.r6CompletedVerified ~= true` olan çağrılar `R6ConstructionVerificationRequired` ile reddedilir (`G3_*` testi PASS).

### Korunan Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`)
- **`F05` W6**, **`R3.3.1-TD01`**, **`R3.4-F02`**, **`U01`**, **`U04`** (depo eğrileri, kapasite düşüş politikası, Shard kapasitesi) ve **`U06`** (offline gıda eşiği & R6/R7 entegrasyonu) kullanıcı onayı ve canlı doğrulama tamamlanmadan üretimde açılamaz.

---

## R6 Güvenlik Kapanışları & `TD01` Backlog Güncellemesi (2026-12-13)

### `R5-OFFLINE-HOOK` — `onOfflineConstructionHook` Hata Yutma & Yan Etki Koruması (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Economy/EconomyLedgerService.luau` (`ComputeOfflineProduction`, `CommitOfflineProduction`)
- **Düzeltme:** Hook artık izole `deepCopy(record)` alır; hook hata fırlatırsa veya `ok == false` dönerse hata yutulmaz ve `CommitOfflineProduction` `UpdateAsync`'i iptal ederek `lastAccountedAt`'i ilerletmez (`A15_failing_hook_aborts_and_preserves_lastAccountedAt` PASS).

### `R5-INTENT-RECOVERY` — `RecoverPendingIntents` R5 Kapasite/Overflow Korunması (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Persistence/DurableSettlement.luau` (`CommitIntent`, `RecoverPendingIntents`) & `EconomyLedgerService.luau` (`CommitRewardIntent`)
- **Düzeltme:** Kalıcı intent içine fonksiyon yazılmadan serileştirilebilir `overflowPolicy` kaydedilir; `RecoverPendingIntents` `recoveryContext.storageCapResolver` ile gerçek 6-kaynak taşma bölümünü yeniden uygular, resolver eksikse fail-closed (`MissingStorageCapResolverForRecovery`) döner (`TaskI_*` testleri PASS).

### `R3.3.1-TD01` — `rewardReceipts` Büyüme Baskısı Notu (AÇIK ÜRETİM AKTİVASYON ENGELİ)
- R5 (`CommitAtomicSpend`, `CommitAtomicExchange`, `CommitOfflineProduction`) ve R6 (`ConstructionStart`, `ConstructionComplete`, `ConstructionCancel`) idempotent makbuzları da `operations.rewardReceipts` defterini paylaşmaktadır. Uzun vadeli güvenli harici arşivleme veya ayrı harcama/inşaat dedup yaşam döngüsü çözülmeden `CompactReceipts` kapalı ve v8 üretim aktivasyonu engelli (`ProductionActivationBlocked`) kalır.

### Korunan Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`)
- **`F05` W6**, **`R3.3.1-TD01`** (ekonomi + inşaat makbuz büyümesi dahil), **`R3.4-F02`**, **`U01`**, **`U04`**, **`U06`**, **`U07`** ve canlı Studio/DataStore doğrulamaları.

---

## R7 Güvenlik Kapanışları (R6 J1–J3) & Aktivasyon Engelleri (2026-12-13)

### `R6-J1` — `AdvanceJobProgress` / Offline / Merge Zaman Damgası Monotonluğu (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Construction/ConstructionService.luau`
- **Düzeltme:** Tüm ilerleme yollarında `job.lastProgressAt = math.max(lastAt, now)` uygulanarak geri giden saatin eski süreyi yeniden işletmesi engellendi (`J1_monotonic_lastProgressAt_never_regresses` PASS).

### `R6-J2` — `SimulateOfflineConstruction` Ortak Tamamlama Doğrulaması (OFFLINE ONARILDI)
- **Konum:** `src/ServerScriptService/Services/Construction/ConstructionService.luau` (`validateJobForCompletion`)
- **Düzeltme:** Offline tamamlama artık online `CompleteConstruction` güvenlik kontrollerini (`jobId`, `completionId`, `kingdomId`, `generation`, sonlu `remainingWork`, hedef bina/çakışma ve Kale/bina tavanları) paylaşır (`J2_offline_corrupt_job_fails_closed_no_free_building` PASS).

### `R6-J3` — İnşaat Sonrası Görev Geri Yükleme Doğrulaması (OFFLINE ONARILDI)
- **Konum:** `ConstructionService.luau` (`ReleaseWorkersFromJob`, `UnassignWorkerFromJob`) & `VillageNpcService.luau` (`CanRestoreWorkerToTemplate`)
- **Düzeltme:** Geçersiz, askıda, başka dünyaya ait veya slotu dolu şablonlar artık `assignedTemplateId` olarak geri yazılmaz; işçi güvenli `Idle` durumuna geçer (`J3_invalid_template_not_restored_worker_idle` PASS).

### Korunan Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`)
- **`F05` W6**, **`R3.3.1-TD01`** (ekonomi + inşaat + köy/eğitim + R8 koleksiyon `rewardReceipts` büyüme baskısı dahil), **`R3.4-F02`**, **`U01`–`U15`** (tümü `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`) ve canlı Studio/DataStore doğrulamaları.

---

## PART 2 (R8–R12) Teknik Bulguları ve Kapanışlar (`development/v0.5`, 2026-12-13)

### Kapatılan R7 Güvenlik Bulguları (`OfflineVerified`)
- **`P2-F01` (Kanonik `gx/gz` Çakışma Uyumu):** `ConstructionService.luau` ve `VillageNpcService.luau` çakışma kontrolleri kanonik `gx`/`gz` alanlarını okuyacak, yazımlar ise `gx/gz` + `localX/localZ` aynalamasını birlikte güncelleyecek şekilde düzeltildi (`r8_r12_part2_tests` ile `OfflineVerified`).
- **`P2-F02` (Zorunlu `loadId` Dedup ve Dünya Bağlamı):** `VillageNpcService.DeliverWorkerLoad` zorunlu boş-olmayan `loadId`, zorunlu tekilleştirme, `maxCarryCapacity` ve R10/R11 `worldContext` (`worldRunId`, `chunkGeneration`, `territoryOwnerUserId`) doğrulamasıyla güçlendirildi (`OfflineVerified`).
- **`P2-F03` (Çoklu Şablon `slotCap` & Dış Hedef Koruması):** `VillageNpcService.ValidateAssignmentTemplate` ve `KingdomMergeService` aynı `targetBuildingId` hedefli tüm şablonların işçi toplamını `slotCap`'e karşı denetler; doğrulanmamış `isExternalTarget` şablonlarını reddeder (`OfflineVerified`).

### Açık Riskler ve Ertelenen Canlı Doğrulamalar (`RuntimeVerificationPending` / `ProductionActivationBlocked`)
- **`P2-R01` (Çok Oyunculu Toprak/Rejoin Yarı-Commit ve Stale-Session Riski):** R11 toprak sahipliği ve 300 sn rejoin köprüsü tek sunucu içi atomik bellek durumu olarak doğrulanmıştır; canlı Roblox sunucular arası hızlı sunucu geçişi + eş zamanlı DataStore kesintisi altında yarı-commit/bayat oturum yarışları canlı ortamda henüz doğrulanmamıştır (`RuntimeVerificationPending`).
- **`P2-R02` (R10–R12 Canlı Roblox Fizik, Replikasyon ve FPS):** Offline Lune VM mikro-ölçümleri (`world81`, `astar50`, `mod1000`, `combat500`) yalnızca Lua mantık maliyetini ölçer; canlı Roblox `workspace:Raycast`, `Humanoid` hareketi, 8 oyunculu istemci replikasyonu ve mobil FPS garantisi **değildir**.
- **Üretim Aktivasyonu Engelli (`ProductionActivationBlocked`):** `SchemaMigrations.SCHEMA_VERSION = 7` ve `9/9` güvenlik bayrağı `false` olarak korunur; `F05 W6`, `R3.3.1-TD01`, `R3.4-F02` ve onaylanmamış `U01–U15` kapanmadan v8 aktivasyonu yapılamaz.

---

## PART 3 (P3-G0 & R13–R19) Teknik Bulguları ve Kapanışlar (`development/v0.5`, 2026-12-13)

### Kapatılan P3-G0 Entegrasyon Bulguları (`OfflineVerified`)
- **`P3-G0-1` (Yetkili Savaş & Fetih Bağlantısı):** `TerritoryConquestService.ResolveConquest` artık `serverVerified = true` boolean'ını reddeder; yalnızca `ArmyCombatServiceV05.GetAuthoritativeBattleRecord` ve `ProgressionResolver` (+ R9) toprak kapasitesi ile fetih gerçekleştirir.
- **`P3-G0-2` (Süreli Dış Yapı İnşaatı):** `StartExternalConstruction`/`CompleteExternalConstruction` R5 `CommitAtomicSpend` + inşaat slotu + `ownershipGeneration` ile bağlandı.
- **`P3-G0-3` (Gerçek SessionFenceRejoin Rejoin Köprüsü):** Salt `sessionId` string kabulü kaldırıldı; `SessionFenceRejoin.CreateRejoinRegistry` + `ValidateSessionAuthority` zorunlu kılındı.
- **`P3-G0-4` (Dayanıklı Ölüm & Gerçek R7 Otomatik Yenileme):** `ProcessUnitDeath` adapter + fence verildiğinde `operations.rewardReceipts` dedup ile kalıcı silim yapar; `TryPaidAutoReplenish` doğrudan `VillageNpcService.StartTraining` kullanır (yetersiz kaynakta `PendingResources` güvenli bekleme).

### Korunan Açık Riskler ve Üretim Aktivasyon Engelleri (`ProductionActivationBlocked`)
- **`F05 W6`**, **`R3.3.1-TD01`** (`rewardReceipts` büyüme baskısı — R13–R18 işlemleri dahil), **`R3.4-F02`**, **`P2-R01`** (kalıcı oyuncu harcaması vs geçici dünya sahipliği yarı-commit riski), **`U01–U26`** (tümü `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false`), canlı `OrderedDataStore` & `MarketplaceService.ProcessReceipt` kapalı tutumu ve tüm **`RuntimeVerificationPending`** canlı Studio/DataStore maddeleri.

---

## R20-A Güvenlik ve Kalıcılık Kapanışları (`development/v0.5`, 2026-12-14)

### Offline Seviyede Kapatılanlar (`OfflineVerified` — Canlı Studio Doğrulaması `RuntimeVerificationPending`)
- **`B1–B6` (PART 3 Güvenlik Kapanışı):** [MutationGuardV05.luau](../src/ServerScriptService/Services/Persistence/MutationGuardV05.luau) ile ortak önkoşul/cross-ledger/epoch/overflow sözleşmesi kuruldu; B1 çark taşması & kapalı paid spin engeli, B2 Dungeon gerçek yetkili savaş & sunucu süresi, B4 Özel Bina R6 süreli inşaat, B5 Arena 180 sn hizalama & iki oyunculu kısmi retry kapatıldı.
- **`R3.4-F02` (`OfflineVerified`):** `DurableSettlement` `CompleteRamReconciliation` için `expectedContext` (`sessionId`, `generation`, `revision`) zorunlu kılındı (`durable_settlement_tests` `145/145` PASS).
- **`TD01` (`OfflineVerified`):** `DurableSettlement.RolloverArchivedEpoch` + `EvaluateReceiptRetentionStatus` eklendi (`purchaseReceipts` ve aktif `pendingIntents` asla silinmez; arşivlenmiş `epoch <= archivedEpoch` istekleri kalıcı olarak `StaleArchivedEpoch` ile reddedilir).
- **`P2-R01` (`OfflineVerified`):** `StartExternalConstruction` harcamayla aynı `UpdateAsync` içinde kalıcı `ExternalConstructionIntent` yazar; dünya/sahiplik kaybında `RecoverExternalConstructionIntent` tek seferlik güvenli iade yapar (canlı çok sunuculu doğrulama `RuntimeVerificationPending`).

### `F05 W6` Garanti Sınırı ve Açık Üretim Engelleri (`ProductionActivationBlocked`)
- **`F05 W6` Garanti Sınırı:** İlk dayanıklı `UpdateAsync` (intent veya commit) yazılmadan önce gerçekleşen ani RAM çökmesinde kayıpsız garanti verilmez; dayanıklı intent/commit yazıldıktan sonraki kurtarma ve çift-ödül koruması deterministiktir. Canlı DataStore doğrulaması olmadan `F05 W6` üretim kapısı kapalı kalır.
- **Üretim Aktivasyonu Engelli (`ProductionActivationBlocked`):** Canlı R20-B Studio/DataStore doğrulamaları, onaylanmamış `U01–U26` parametreleri, `F05 W6` canlı kanıtı ve `9/9` güvenlik bayrağı `false` korunmaktadır.

---

### R20 FINAL Güncellemesi (2026-12-14)
- **Kapatılan Offline Runtime Kusurları (`V05GameRuntime.luau`):**
  - 12 §3 güvenlik/entegrasyon boşluğu (node bazlı `GatherResource`, gerçek `AssignWorker`, adım kapılı `ExploreMove`, sunucu otoriteli RNG/epoch/dayKey/raid/safeVillage, transient flush, 60 sn TTL yenileme, otomatik zamanlayıcılar, otomatik 2P Arena kaydı, sanitize + dirty-throttled snapshot, izole debug kapısı).
  - Çok oyunculu yabancı oyuncu sahiplik reddi (`Raid Warn/Start/Resolve`, `BuildExternal Complete`, `Dungeon Complete`).
  - `migrationHook` → `SchemaV8Migration.MigrateToV8` imza onarımı, `DisconnectPlayer` `ReleaseSession` → `OnPlayerDisconnected` kilit sıralaması, RAM temizliği `.state` alanı onarımı.
- **Açık Canlı Doğrulama & Denge Riskleri:**
  - `F05` (canlı Roblox DataStore çökme/timeout penceresi), canlı Studio Play / 2P–8P FPS / `workspace:Raycast` ve `IsolatedDataStoreTest` doğrulamaları `NotRun` / `RuntimeVerificationPending` olarak açıktır.
  - `U01` vs `U04` gözlemi: Temel M0 Altın depo tavanı `4,000`, Merge 1 ücreti `10,000`'dir (Hazine yükseltmesi gerektirir); tüm `U01/U04/U06–U26` değerleri `PROVISIONAL_UNAPPROVED = true` korunmaktadır.
