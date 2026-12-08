# Idle Kingdoms — Teknik Bulgular ve Öncelikli Kusur Listesi (`TECHNICAL_FINDINGS.md`)

**Referans Commit:** `cdf2513` · **Yöntem:** Doğrudan kaynak kodu incelemesi ve statik denetim (`scratch/g9_static_audit.py`).  
**Öncelikler:** `P0` (Veri kaybı / çoğaltma / kritik güvenlik / temel ilerleme engeli) · `P1` (Önemli mekanik hatası veya eksik entegrasyon) · `P2` (Denge, bellek/kullanılabilirlik veya ikincil kusur) · `P3` (Gelecek iyileştirme).

---

## 1. Özet Tablo

| FindingId | Tür | Öncelik | İlgili MechanicId | Başlık |
|---|---|---|---|---|
| **F01** | **Kanıtlanmış Kod Kusuru** | **P0** | `MECH-037` | Dünya bossu `rewardId` sunucular arası çakışma (`spawnGen = 1`) → geçerli ödülün yanlışlıkla reddi |
| **F05** | **Kanıtlanmış Mimari Risk & Boşluk** | **P0 / P1** | `MECH-031`, `MECH-032`, `MECH-037`, `MECH-038` | G6.4 & G8.3 ödül kalıcılığı (çökme penceresi, pending retry eksikliği, WorldBoss-Merge yarışı, paylaşılan 32'lik `recentRewardIds` taşması) |
| **F02** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-037`, `MECH-026`, `MECH-027` | Dünya bossu asker döngüsü `CombatService`'ten kopuk: çift saldırı, `HoldPosition`/muhafızlık ihlali, atamasız angajman |
| **F03** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-035`, `MECH-026` | `GetAssignedTerritoryGuardCount` fiziksel mesafe kontrolü yapmıyor → güvenli köydeki askerle süresiz bölge tutma |
| **F06** | **Kanıtlanmış Kod Kusuru (Kısmi Kaçak)** | **P1** | `MECH-034`, `MECH-036`, `MECH-037`, `MECH-039` | 7/7 prod bayrağı `false` ancak `SendDuelInvite` ön-kapısız (`F06-A`) ve `StoneGolem` kapalıyken 3D spawn oluyor (`F06-B`) |
| **F08** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-001`, `MECH-012`, `MECH-026` | `OnSessionLost` `UnitService`/`CombatService` freeze etmiyor |
| **F09** | **Kanıtlanmış Kod Kusuru** | **P1** | `MECH-001`, `MECH-036`, `MECH-037` | `RecordDuelResult` aynı `32`'lik `recentRewardIds` halkasını paylaşıyor → Düello/Encounter/Boss dedup taşması |
| **F04** | **Kanıtlanmış Kod Kusuru** | **P2** | `MECH-017` | `ProductionService.deliveredJobIds` sınırsız bellek büyümesi |
| **F07** | **Kanıtlanmış Kod Kusuru** | **P2** | `MECH-037` | `WorldBossService.soldierAttackTimers` ölen asker / ayrılan oyuncu temizliği eksik |
| **F11** | **Kanıtlanmış Eksik Bağlantı** | **P2** | `MECH-016`, `MECH-038` | `WorldSessionService` resetinde `TradeService.CleanupPlayer` çağrılmıyor |
| **F12** | **Potansiyel Risk / Tutarsızlık** | **P2** | `MECH-022`, `MECH-031` | `EquipItem` güvenli köy kontrolü yapmıyor; `KingMoveInput` `IsInitialized`/`IsTransitionUnknown` kontrol etmiyor |
| **F10** | **Kanıtlanmış Küçük Tutarsızlık** | **P3** | `MECH-024`, `MECH-025` | `PlayerStateService.ensureProfileDefaults` M2/M3 standartlarını eksik listeliyor (`RNGService.InitPlayer` telafi ediyor) |

*(Toplam: **12** bulgu — **1 P0**, **1 P0/P1**, **5 P1**, **4 P2**, **1 P3**; **10** kanıtlanmış kod kusuru, **2** mimari risk/tutarsızlık.)*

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
