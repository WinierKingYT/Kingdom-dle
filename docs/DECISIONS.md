# Teknik Kararlar (ADR)

## DEC-001: Rojo 7.7.1 + Roblox Studio MCP Hibrit Akış
- **Tarih:** 2026-12-06
- **Bağlam:** Proje başlangıcında Rojo kurulu değildi; kullanıcı onayıyla `Rojo 7.7.1` ve Studio eklentisi kuruldu.
- **Karar:** Kaynak kodların tek doğruluk kaynağı `src/` + `default.project.json` olacak; Rojo (`rojo serve`) ile Studio senkronize edilebilir, canlı Play/doğrulama için Roblox Studio MCP kullanılmaya devam edilir.
- **Gerekçe:** Git sürüm takibi, temiz dosya yapısı ve gerektiğinde tek komutla `.rbxlx` derleme imkânı sağlar.

## DEC-002: İzometrik Kamera İçin Dar FOV `Scriptable` Perspektif Fallback
- **Tarih:** 2026-12-06
- **Doğrulama:** Studio `0.749.0.7491426` üzerinde `Enum.CameraType.Orthographic` (`false`) ve `Camera.ProjectionMode` (`false`) test edildi; gerçek ortografik kamera API'si mevcut değil.
- **Karar:** `Enum.CameraType.Scriptable` + dar görüş açısı (`FieldOfView = 22`) + sabit izometrik açı (45° yaw, 42° pitch) kullanılacak.
- **Gerekçe:** Tüm Roblox istemcilerinde (masaüstü ve mobil) kararlı çalışır, yayınlanabilir ve izometrik 2.5D hissini temiz biçimde verir.

## DEC-003: Varsayılan Avatarın Devre Dışı Bırakılması
- **Tarih:** 2026-12-06
- **Karar:** `Players.CharacterAutoLoads = false` olarak ayarlanacak.
- **Gerekçe:** Oyuncu köyünü üstten/izometrik kamerayla yönetir; avatar doğması gereksiz fizik, kamera çakışması ve kontrol karmaşıklığı yaratır.

## DEC-004: NPC Görsel Katmanı (S3 İçin Hazırlık)
- **Tarih:** 2026-12-06
- **Doğrulama:** `BillboardGui` + `ImageLabel` (`ImageRectSize` / `ImageRectOffset`) desteklendiği doğrulandı.
- **Karar:** S1'de NPC uygulanmayacak. S3'te oyun mantığı sunucuda, görsel sunum istemcide/BillboardGui veya hafif placeholder modellerle ayrıştırılmış olacak.

## DEC-005: 4 Plot'lu Dünya ve 12×12 Yerel Grid
- **Tarih:** 2026-12-06
- **Karar:** Dünya merkezde boş rezerv alanı bırakacak şekilde 2×2 yerleşimli 4 plot içerir. Her plot `12×12` grid (`CELL_SIZE = 6` stud, toplam `72×72` stud) kullanır. Tüm koordinatlar plot merkezine göre yerel grid `(gx, gz)` olarak hesaplanır.
- **Gerekçe:** İki oyunculu test ve gelecekteki 4+ oyunculu genişleme ile kalıcı kayıt (S4) için dünya konumundan bağımsız grid koordinatları gereklidir.

## DEC-006: MCP `execute_luau` Modül Önbelleği ve Studio-Only Test Hook
- **Tarih:** 2026-12-06
- **Teknik Bulgu:** Roblox Studio'da MCP `execute_luau(datamodel_type="Server")` komutu, `ServerScriptService.Bootstrap`'ın çalıştığı canlı sunucu VM'sinden ayrı bir `require()` önbelleği kullanır. Bu nedenle `execute_luau` içinden doğrudan `require(EconomyService)` çağrıldığında canlı oyuncu state'ine erişilemez.
- **Karar:** `Bootstrap.server.luau` içine yalnızca `if RunService:IsStudio() then` korumasıyla `ServerScriptService.StudioTestHook` (`BindableFunction`) eklendi. Yayınlanmış (production) Roblox sunucularında hiç oluşturulmaz ve istemciden erişilemez.
- **Gerekçe:** Üretim oyununa hiçbir arka kapı/hile eklemeden, canlı sunucu state'i üzerinde güvenilir servis seviyesi doğrulama yapılmasını sağlar.

## DEC-007: Ortak Emir & Birim Altyapısı (V0.2 — F1)
- **Tarih:** 2026-12-06
- **Bağlam:** V0.2 tasarımında Basit Kontrol, Gelişmiş RTS Kontrol ve Otomasyon'un ayrı simülasyonlar yerine tek bir emir hattı kullanması gerekiyor.
- **Karar:** `ReplicatedStorage/Shared/UnitCommands.luau` ortak emir tiplerini (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`) tanımlar. Sunucu tek bir `IssueUnitCommand(unitIds, commandType, payload)` girişiyle hem `UnitService` (işçiler) hem `CombatService` (askerler) birimlerini yönetir. Manuel emirler `orderSource = "Manual"` olarak işaretlenir; otomasyon manuel emri izinsiz değiştiremez.
- **Gerekçe:** Mevcut çalışan `UnitService` ve `CombatService` bozulmadan F2 (Çift Kontrol), F4 (Playable King) ve F5 (Squad/Ordu) için temiz genişleme zemini sağlar.

## DEC-003 (Güncelleme — V0.2): Özel 2.5D Playable King
- **Tarih:** 2026-12-06
- **Güncelleme:** `Players.CharacterAutoLoads = false` ve `Scriptable` kamera kararları korunur; ancak F4 aşamasında klasik Roblox avatarı yerine NPC'lerle aynı ölçekte özel bir 2.5D hükümdar karakteri eklenecektir.

## DEC-008: G0 Temel İyileştirme Kararları (Schema v2, Ordu Kapasitesi & Komut Güvenliği)
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. `PlayerStateService` şeması `v2`'ye yükseltildi (`combat.soldiers`, `combat.campConquered`, `rng` kaydedilir; `v1 → v2` migration güvenli). `UpdateAsync` + `sessionId` ile eş zamanlı oturum çakışması engellenir; `StudioTestHook` ile kaynak eklenen test oturumları `MarkTestSession` ile gerçek DataStore'a yazılmaz.
  2. İşçi kapasitesi (`Ev +2`, `Kale +2`) ile asker kapasitesi (`Kışla +5`) ayrıldı (`BuildingService.GetArmyCapacity`).
  3. `UnitCommands.isValidWorldPos` tüm `Move` emirlerinde `NaN`, `±Inf` ve `PAN_BOUNDS` kontrolü yapar; `RNGService` `requestId` ile mükerrer Roll isteklerini ayırır; `KingService` `1.5 sn` girdi kesintisinde Kralı otomatik durdurur.
  4. Çevrim dışı üretim artık aktif Ana Bina varyantının `productionMult` bonusunu hesaba katar. Shard harcama sistemi henüz uygulanmadı (G1'de planlı).

## DEC-009: Ortak Dünya Grid A* Navigasyon Mimarisi (G1)
- **Tarih:** 2026-12-06
- **Bağlam:** İşçiler, askerler, Kral ve gelecekteki düşman NPC'ler anchored 2.5D modellerdir; surlar ve yeni binalarla dinamik engel güncellemeleri gerekir.
- **Karar:** Roblox `PathfindingService` (fiziksel Humanoid + asenkron navmesh) yerine `NavigationService.luau` içinde **Dünya-Geneli Grid A\*** (`CELL = 6` stud, `[-144, 144]` alan, köşe kesme önlemeli 8 yönlü A\*, `MAX_ITERATIONS = 900`) ve ortak `FollowPath` kullanıldı. Kral her karede A* hesaplamak yerine O(1) `IsWalkableWorldPos` + X/Z eksen kaydırma kullanır.
- **Ölçülen Performans:** 20 NPC rota hesabı `1.11 ms` (`0.055 ms/rota`), 50 NPC çapraz harita rota hesabı `5.55 ms` (`0.111 ms/rota`).

## DEC-010: G1.1 Regresyon Düzeltmeleri & G2 Genel Savaş Altyapısı
- **Tarih:** 2026-12-06
- **G1.1:** `CombatService` (`Return` → `homePos`, `Stop`/`HoldPosition` rota iptali, `AttackCamp` `applied == 0` reddi), `UnitService` (atomik `Move`/`Gather`/`Return` doğrulama + `navVersion` güncellemesi), `NavigationService` (çapraz köşe kontrolü + adım sınırı `CELL * 0.85`), `PlayerStateService` (`sessionLockExpiresAt = 180 sn`, `saveInProgress` kilidi, `120 sn` periyodik kayıt).
- **G2:** `CombatService` `EnemyCamp` bağımlılığından çıkarılıp genel `targetId` (`EnemyCamp` veya canlı mob `Slime_1`) + ortak `DamageMob` sözleşmesine geçirildi. İlk açık dünya düşmanı `Config.ENEMIES.Slime` (`60 Can`, aggro/leash/respawn, `+15 Odun, +10 Taş, +15 Gıda, +5 Parça`) eklendi. `KingService` ortak savaşa bağlandı (`100 Can`, `18 Hasar`, `F` / `[Saldır]` butonu, yenilgide sıfır kayıpla köyde yeniden doğma).

## DEC-011: G2.1 Regresyon Düzeltmeleri & G3 Genel RNG / Shard Sistemi
- **Tarih:** 2026-12-06
- **G2.1:** `CombatService` kamp karşı saldırısı ve fetih sıfırlaması yalnızca `EnemyCamp` hedefindeki askerlere sınırlandı; mob yeniden doğuşları `spawnGen` sayacıyla eski emirlerden ayrıldı; RTS sağ tık `Mobs` klasöründen `MobId` çözümleyerek `targetId` gönderir; `KingService.GetHealth` + HUD canlı Kral canı eklendi; `PlayerStateService` `UpdateAsync` ile atomik `saveRevision` oturum sahipliği ve derin kopya snapshot kullanır.
- **G3:** `Config.RNG.TABLES` ile veri odaklı genel Roll tabloları (`RNGService.RollTable`), sınırlı bellekli (`MAX_DEDUP_IDS = 32`) FIFO mükerrer koruma, `RNGService.UnlockWithShards` (`Ekonomi: 100 Parça`, `Askeri: 150 Parça`) ve `Config.RNG.TABLES` üzerinden dinamik olasılık gösteren RNG arayüzü eklendi.

## DEC-012: G3.1 Güvenlik Sertleştirmesi & G4 Playable King Ekipman Altyapısı
- **Tarih:** 2026-12-06
- **G3.1:** `RNGService` kaynak harcamadan önce tüm tablo girişlerini doğrular, `requestId` uzunluğunu (`<= 64`) kontrol eder ve `Serialize` sırasında koleksiyonun derin kopyasını alır; `HUDController` her Roll tıklamasında benzersiz `requestId` gönderir.
- **G4:** `Config.GetContentDef` ile `KeepVariant`, `Weapon` (`WoodenSword`, `IronSword`, `RoyalSword`) ve `Armor` (`LeatherArmor`, `IronArmor`, `RoyalArmor`) tek ortak içerik kataloğunda birleştirildi. `RNGService.RollTable` hem `KeepVariantBanner` hem `EquipmentBanner` için ortak çalışır; `Slime` ölümünde `%35` olasılıkla `GrantMobLoot` tetiklenir. `KingService.RefreshStats` zırh değişiminde `math.min(hp, maxHp)` uygular (sınırsız can yenileme engellendi). `PlayerStateService` `SCHEMA_VERSION = 3` migration ile eski kayıtlara başlangıç ekipmanlarını ekler.

## DEC-013: V0.3 Dünya, Tükenebilir Kaynak & `WorldRunId` Mimarisi (W0)
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **İnşaat İzni Modeli:** Ana köy güvenli inşaat alanı + açık dünyada bölge izinli üretim kampları (Oduncu/Madenci Kampı) ve kuleler (Yaklaşım 1). Sınırsız dünya inşaatı uygulanmaz.
  2. **Tükenebilir Kaynaklar (`ResourceService`):** Ağaç (`50` Odun) ve Kaya (`60` Taş) atomik kapasite tüketir; tükendiğinde model ve `NavigationService` engeli kaldırılır, yeni benzersiz kimlikle uygun boş noktada yeniden doğar. Tarla (`Farm`) tükenmez düzenli üretim olarak ayrılır.
  3. **Kalıcı Profil vs `WorldRunId`:** Mevcut DataStore şeması bozulmadan W6'da `permanent` + `activeWorldRun` ayrımına geçilecektir; ilk aşamada `TeleportService`/`MemoryStoreService` bağımlılığı eklenmez.

## DEC-014: V0.3 Ek Tasarım — Civilization Skill Tree, Bina Sınırları, Pasif Altın & Modifier Mimarisi
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Gelişim Ayrımı:** Civilization Skill Tree dünya bazlıdır (yeni dünya/Merge ile sıfırlanır); Merge Progression kalıcıdır ve yeni Skill Tree dalları/birimler/binalar açar.
  2. **Bina Sınırları:** Grid/arazi sahipliğinden bağımsız, veri odaklı sınırlar (`House: 3`, `Barracks: 1`, `LumberCamp: 1`, `MiningCamp: 1` — geçici) Skill Tree ile genişletilir.
  3. **Pasif Altın (`Gold`):** Bina başına ayrı döngü yerine merkezi `EconomyService` tick'i kullanılır (`House Lv.1/2/3 = 5/10/15 Gold/dk` — geçici, Skill Tree ile açılır).
  4. **Ortak Modifier Katmanı:** `Global`, `Worker`, `Soldier`, `King`, `Building`, `ResourceType`, `ProductionCamp` kapsamlarında toplamsal ve üst sınırlı (additive/bounded) hesaplanır; `ResourceService` fiziksel kaynak kapasitesini aşamaz.
  5. **Aşamalı Uygulama (P1):** Tam Skill Tree hemen yazılmaz; P1 aşamasında yalnızca ilk 3 yetenek (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`) uygulanacaktır. Tüm sayısal değerler geçicidir (provisional).

## DEC-015: W1.1 Görev Kalıcılığı, Offline Sınırı & W2 Ortak Dünya Bölgeleri
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **W1.1 Kalıcı İşçi Niyeti:** `UnitService` işçi görevini geçici düğüm kimliğinden (`targetResourceId`) ayırıp `assignedResourceType` + `assignedRegionId` olarak saklar. Tüm uygun kaynaklar tükendiğinde işçi `"WaitingForResource"` durumuna geçer ve `2 sn` aralıkla kontrollü yeniden kontrol yapar (her Heartbeat'te dünya taraması yok); manuel `Stop`/`HoldPosition` niyeti temizler.
  2. **W1.1 Offline Üretim Politikası:** `Config.OFFLINE.ALLOW_DEPLETABLE = false` ile tükenebilir `Wood`/`Stone` çevrim dışı kazancı geçici olarak devre dışı bırakıldı (yalnızca tükenmez `Food` hesaplanır); nihai `WorldRunId`/Outpost politikasında güncellenecektir.
  3. **W2 Ortak Dünya & Birleşik Sınırlar:** `Config.WORLD_BOUNDS` (`[-180, +180]`) Kamera, Kral, `UnitCommands` ve `NavigationService` (`MIN_N = -30, MAX_N = 30`) için tek doğruluk kaynağıdır. `Config.REGIONS` (`SharedForest` 8 Ağaç, `SharedQuarry` 6 Kaya) ve `Config.PROTECTED_ROADS` veri odaklı tanımlandı. Tükenen kaynaklar bellekten (`nodes[id] = nil`) hemen silinir ve sınırlı yeniden doğuş denemesi kullanır.
  4. **Onaylanan Sıralama:** `W2 → W3 (Üretim Kampları) → P1 (Civilization Progression) → P2 (Passive Gold) → W4–W5`.

## DEC-016: W2.1 Erişilebilirlik/Yenileme & W3 Üretim Kampları Mimarisi
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **W2.1:** `ResourceService.FindReachableActive` en yakın `4` adayı A\* ile test ederek geometrik olarak yakın ama erişilemez düğümlerde takılmayı önler; merkezi `15 sn` bölge yenileme döngüsü kalıcı kaynak azalmasını engeller; `SimpleAutoBalance` artık `Tree_1/Rock_1/Farm_1` yerine kaynak türü (`Wood/Stone/Food`) kullanır.
  2. **W3 Üretim Kampları (`BuildingService`):** `LumberCamp` (`SharedForest`, `40 Odun + 15 Taş`, `3` işçi, `30` stud yarıçap, sınır `1`) ve `MiningCamp` (`SharedQuarry`, `50 Odun + 20 Taş`, `3` işçi, `30` stud yarıçap, sınır `1`) veri odaklı `Config.BUILDINGS` + `GetBuildingLimit` ile tanımlandı. Kamp kurmak çevredeki kaynakları özel mülkiyete çevirmez; kaynaklar ortak kalır.
  3. **Kamp Kayıt & Çakışma Politikası (`W3-T22`):** Kamplar mantıksal kimlik (`id`), `definitionId`, `level`, `regionId`, `(x, z)` ve `active` durumuyla kaydedilir. Yeniden girişte eski konum doluysa kamp silinmez ve başkasının binası kaldırılmaz; aynı bölge içinde güvenli boş alternatif nokta seçilir.
  4. **Manuel Emir & Kapasite Kuralı:** Manuel RTS emri alan kamp işçisinin `autoEnabled = false` olur (otomasyon ezmez); kamp üyeliği ve kapasite sayımı işçi kamptan çıkarılana kadar korunur (`ResumeAuto` ile otomasyona döner).

## DEC-017: W3.1 Temizliği & P1 Civilization Progression (SkillService + ModifierService)
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **W3.1:** `UnitService` içindeki mükerrer kamp fonksiyonları (`-466` satır) temizlendi; `SimpleAutoBalance` kamp üyeliklerini korumaya alındı; `BuildingService.InitCamps` tüm alternatif noktalar doluysa kampı silmek yerine `pendingPlacement = true` olarak korur ve `nextCampSeq` çakışmasını önler.
  2. **P1 Skill Tree (`SkillService`):** İlk 3 yetenek (`WoodGatherSpeed` Lv.5, `WorkerCarryCapacity` Lv.5, `HouseCapacity` Lv.3 → `3/5/8/12`) sunucu otoriteli atomik `TryUpgrade` ile eklendi; `PlayerStateService` `SCHEMA_VERSION = 4` (`civilizationSkills`) ile geriye dönük uyumlu kaydedilir.
  3. **Ortak Modifier Çekirdeği (`ModifierService`):** `WoodGatherSpeed` (`base / (1 + bonus)`, min `0.8 sn`), `WorkerCarryCapacity` (`base + lv`), `HouseCapacity` (tablo) ve mevcut RNG çarpanları tek merkezde birleştirildi; döngüsel bağımlılık yoktur.
  4. **Bina Sınırları:** `House: 3`, `Barracks: 1`, `LumberCamp: 1`, `MiningCamp: 1` (geçici). Eski kayıtlardaki sınır üstü binalar silinmez; yükseltme yeni bina sayılmaz.
  5. **İstemci Modülerliği:** Skill Tree kart arayüzü bağımsız `SkillTreeUI.luau` modülünde tutuldu.

## DEC-018: P1.1 Regresyon Düzeltmeleri (Veri Odaklı SkillService, Yük Koruması, Bekleyen Kamp & Oturum Kilidi)
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Dinamik `SkillService` & `SkillTreeUI`:** Sabit 3 yetenek listesi kaldırıldı; yetenek sırası, kategori etiketleri, `bonusDisplay`, ön koşul doğrulaması (`prerequisites`) ve çoklu kaynak maliyetleri `Config.SKILLS` üzerinden dinamik okunur.
  2. **Yük Koruması (`WaitingForDropoff`):** `UnitService` teslimat yolu kapandığında işçiyi `WaitingForResource` yerine `WaitingForDropoff` durumuna geçirir; `carryAmount` ve `carryResourceType` korunur, teslimat mesafesi (`<= 10` stud) doğrulanır ve kredi öncesi yük sıfırlanarak mükerrer teslimat engellenir.
  3. **Bekleyen Kamp & İnşaat İzni Ayrımı:** `BuildingService.TryPlaceBuilding` `worldPlacement = true` yapılarını ana köyde reddeder; `pendingPlacement` kampları etkinleştirilemez ve üretim/teslimat yapamaz; `TryRelocatePendingCamp` mevcut kaydı yerinde yerleştirerek ücretsiz mükerrer kamp oluşumunu engeller.
  4. **Katı Kalıcı Veri Güvenliği:** `PlayerStateService` yükleme durumlarını (`NewPlayer`, `Loaded`, `LockConflict`, `LoadFailed`, `SessionLost`) ayırır; `Bootstrap` yükleme başarısızsa oturum başlatmaz ve tüm oyun Remote'larını `requireSession` ile korur. `UpdateAsync` çakışmasında `SessionLost` tetiklenir ve `EconomyService.LockPlayer` devreye girer. Studio test verileri `IdleKingdoms_Studio_V1` DataStore'u ile üretimden izole edilir.

## DEC-019: P2 Passive Gold Economy Mimarisi (`Gold`, `PassiveIncomeService`, `Taxation` & Schema v5)
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Atomik Çoklu Para Birimi (`EconomyService`):** `Gold` temel cüzdana eklendi (`Wood`, `Stone`, `Food`, `Gold`); tüm maliyet/ekleme çağrıları sonlu/negatif olmayan değer ve geçerli para birimi kontrolünden geçer, `TrySpend` tam atomiktir.
  2. **Veri Odaklı Bina Pasif Geliri:** `Config.BUILDINGS.House` `maxLevel = 3` ve `passiveIncome.ratesPerMinByLevel = { 5, 10, 15 }` ile tanımlandı; gelecekte `Market`/`Treasury`/`Bank` özel servis kodu olmadan eklenebilir. Yalnızca inşa edilmiş, oyuncuya ait ana köy yapıları sayılır.
  3. **Merkezi `PassiveIncomeService`:** Bina başına döngü açılmaz; tek sunucu tick döngüsü (`TICK_INTERVAL = 1.0 sn`) gerçek `dt` ve kesirli birikim (`fractionalGold`, `EPSILON = 1e-9`) ile çalışır (tick aralığından bağımsız kesin toplam). Bina/yetenek değişimi öncesi `FlushNow` çağrılarak yeni oran yalnızca sonraki süreye uygulanır.
  4. **Economy Skill Tree & Modifier Ayrımı:** `Taxation` (`60 Odun + 40 Taş`, Altın ön koşulu yok) ve `TaxEfficiency` (`Lv.1..5`, `+%10/lv`, `100 × hedef seviye Altın`) eklendi. `ModifierService` doğal kaynak RNG `productionMult` bonusunu pasif `Gold` üretiminden kesin olarak ayrı tutar.
  5. **AFK, Offline & Schema v5:** Online/AFK iken pasif altın üretimi sürer, çıkışta durur; offline `Gold` üretimi P2'de uygulanmaz (W6'da değerlendirilecek). `PlayerStateService` `SCHEMA_VERSION = 5` migration ile `Gold` alanı olmayan eski kayıtları sıfırlamadan `Gold = 0` olarak yükler.

## DEC-020: P2.1 Plot & Kayıt Güvenliği (`ReleaseSessionLockOnly` & `StudioTestSuite`)
- **Tarih:** 2026-12-06
- **Bağlam:** 4 plot doluyken 5. oyuncu bağlandığında DataStore kilidi alındıktan sonra boş plot bulunamadığı için başlatılmamış servislerle `SavePlayer` çağrılması mevcut kaydı sıfırlama riski taşıyordu.
- **Kararlar:**
  1. `PlayerStateService` üzerinde `playerInitialized` durumu eklendi (`MarkInitialized`/`IsInitialized`). Tam olarak başlatılmamış oyuncu için `SavePlayer` reddedilir ve `requireSession` tüm Remote'ları engeller.
  2. `ReleaseSessionLockOnly` yalnızca `sessionId` ve `sessionLockExpiresAt` alanlarını sahiplik + `saveRevision` doğrulamasıyla temizler; kayıtlı ilerlemeye dokunmaz.
  3. `Bootstrap.onPlayerAdded` servis kurulumunu `pcall` ile korur; `NoFreePlot` veya kurulum hatasında tüm geçici servisler temizlenir ve yalnızca kilit bırakılır.
  4. Studio-only test akışları `Services/StudioTestSuite.luau` modülüne ayrılarak `Bootstrap.server.luau` büyümesi sınırlandı.

## DEC-021: W4 Askeri Otomasyon, Kamp Muhafızları & Çok Hedefli Moblar
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Kamp Muhafız Modeli:** Her asker kalıcı görev niyetini (`persistentId`, `assignedGuardCampId`, `autoEnabled`) geçici hedeften (`targetId`, `targetGen`) ayrı tutar. `Config.CAMP_GUARD` (`MAX_GUARDS = 5`, `GUARD_RADIUS = 24`, `MAX_CHASE_DISTANCE = 36`, `SCAN_INTERVAL = 0.5 sn`, `REPATH_INTERVAL = 0.75 sn`) veri odaklıdır ve `ModifierService` üzerinden gelecekteki Skill Tree / Merge / W5 kule istatistiklerine hazırdır.
  2. **Çok Hedefli Moblar & Güvenli Köy Sınırı:** `CombatService` mob hedeflemesi Kral + askerler + kamp muhafızlarını birlikte değerlendirir; `ResourceService.IsInsideAnyPlot` ile mobların ana köy içine girmesi engellenir; takip ve yuvaya dönüş `NavigationService` A\* + son yakın menzil adımıyla engellere saygılı yürür.
  3. **Emir Önceliği:** Genel `AttackCamp` çağrısı varsayılan olarak kamp muhafızlarını korur (`assignedGuardCampId ~= nil` atlanır); manuel RTS emirleri otomasyonu durdurur ama kamp üyeliğini korur (`ResumeAuto` ile devam eder).
  4. **Kayıt & Yaşam Döngüsü:** Asker kayıtları Schema v5 uyumlu biçimde `assignedGuardCampId` ve `autoEnabled` saklar (geçici model/hedef/rota kaydedilmez); `pendingPlacement` kampında muhafızlık üyeliği korunur ama savaş/hareket başlatılmaz.

## DEC-022: W4.1 Savaş, Güvenli Alan Navigasyonu & Genelleştirilmiş Footprint
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Kontrollü Mob Rota & Hedef Taraması:** `CombatService` başarısız mob rota hesaplamalarında `unreachableRetryTimer` (`2.0 sn`) uygular; hedef taraması `0.4 sn` aralıklı sticky taramaya çekildi ve hasar öncesi hedef geçerliliği + güvenli plot sınırı yeniden doğrulanır.
  2. **Güvenli Alan Kaçınmalı A\* (`NavigationService`):** `ComputePath` ve `FindNearestWalkable` için isteğe bağlı `avoidSafePlots` parametresi eklendi; moblar yalnızca son konumda değil rota boyunca ana köy plot hücrelerinden geçmez. Normal işçi, Kral ve asker navigasyonu etkilenmez.
  3. **Veri Odaklı Footprint & Sıfır Kaymalı Yeniden Yükleme:** `BuildingService.validateWorldFootprint` (`sizeX × sizeZ`) sabit `2×2` varsayımını kaldırdı; kesin merkez-anchor dönüşümü ve kaydedilen `anchorNx`/`anchorNz` ile `2×2` kampların yeniden yüklemede `+6` stud kayması giderildi.

## DEC-023: W5 Dünya Tehditleri, `ArcherTower` Savunma Yapıları & Schema v6
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Tehdit & Manuel Durdurma Ayrımı:** `CampRecord.threatState` (`Safe | Threatened | UnderAttack | Recovering`) oyuncunun `camp.active` manuel durdurma bayrağından ayrıdır. Tehdit yalnızca yeni toplamayı durdurur; işçiler taşınan yükü `WaitingForDropoff` ile korur, kamp yıkılmaz ve işçi kalıcı ölmez.
  2. **Merkezi Kule & Tehdit Döngüsü:** `ArcherTower` (`1×1`, `80W + 60S`, `Dmg 12`, `1.5 sn`, `24 stud`, `MaxCount 2`) `BuildingService` içinde kamplardan ayrı `DefenseRecord` olarak saklanır ve `CombatService` tek merkezi döngüsünde PvE-only sticky hedefleme + `DamageMob` atomik ödül geçişiyle çalışır (kule başına `Heartbeat` yok). Kozmetik ok ışını `TowerShot` olayıyla istemcide `Debris` ile temizlenir.
  3. **Sunucu Kontrollü Prototip Erişimi:** `ArcherTower` `unlockRequirements = { minMerge = 2 }` tanımını taşır; prototipte `Config.PROTOTYPE_ACCESS.ALLOW_ARCHER_TOWER` yalnızca sunucuda (`BuildingService.CheckUnlockAccess`) değerlendirilir.
  4. **Schema v6 & Studio Test Kilit Güvenliği:** `PlayerStateService` `SCHEMA_VERSION = 6` ile `defenses` dizisini (ve mevcut `v1–v5` kayıtları için boş `defenses = {}` migration'ını) ekledi; `MarkTestSession` işaretli Studio oturumlarında `SavePlayer(player, true)` çıkışta veriyi yazmadan `ReleaseSessionLockOnly` çağırarak bir sonraki Studio Play'de `LockConflict` oluşmasını engeller.

## DEC-024: W6.0 Dünya Kimlikleri, Tek Anahtarlı Profil/Medeniyet Ayrımı & Modern `ReservedServerId` Politikası
- **Tarih:** 2026-12-06
- **Bağlam:** Bağlantı kopması veya sunucu kapanmasında ilerleme kaybını önlemek ve gelecekteki M1 Merge sistemine atomik temel hazırlamak için kalıcı oyuncu verileri ile geçici medeniyet verilerinin ayrılması ve dünya oturumu politikasının netleştirilmesi gerekti.
- **Kararlar:**
  1. **Dörtlü Kimlik Ayrımı:** `UserId` (kalıcı oyuncu), `WorldRunId` (mantıksal ortak dünya, `JobId`'den bağımsız), `CivilizationRunId` (oyuncunun dünyadaki medeniyet koşusu) ve `JobId` (geçici fiziksel sunucu — asla kalıcı dünya kimliği olarak kullanılmaz).
  2. **Tek DataStore Anahtarı İçinde Mantıksal Ayrım (Schema v7):** `persistentProfile` ve `activeCivilization` aynı `player_<userId>` kaydında tutulur; böylece Yeni Dünya ve gelecekteki Merge geçişleri tek atomik `UpdateAsync` işleminde tutarlı güncellenir ve DataStore bütçesi ikiye katlanmaz.
  3. **Güncel Roblox Teleport Standardı:** Eski `ReserveServerAsync`/`ReservedServerAccessCode` yerine `TeleportOptions.ReservedServerId` (`HttpService:GenerateGUID(false)`) + `TeleportService:TeleportAsync` benimsenir. `TeleportData` yetkili veri kabul edilmez. `MemoryStoreService` erken kurulmaz; yalnızca ileride çok sunuculu dünya keşfi gerektiğinde eklenir.
  4. **Üretim Güvenliği & Kapsam Sınırı:** Yeni dünya sıfırlaması üretimde `Config.WORLD_SESSION.ALLOW_NEW_WORLD_IN_PROD = false` ile varsayılan kapalıdır. Ortak dünya kaynak düğümü snapshot'ı W6 kapsamı dışındadır ve medeniyet devamlılığından açıkça ayrı raporlanır. Detaylı analiz: `docs/W6_ARCHITECTURE_AND_POLICY.md`.

## DEC-025: W6.1/W6.2 Schema v7 Migration, `WorldSessionService` & Atomik Geçiş Koruması
- **Tarih:** 2026-12-06
- **Kararlar:**
  1. **Geriye Uyumlu & İleri-Sürüm Korumalı Migration (`v1–v6 → v7`):** `PlayerStateService` desteklenmeyen gelecek sürümleri (`ver > 7`) sessizce düşürmek yerine `"LoadFailed"` ile reddeder ve kaydı korur. Mevcut `v6` kayıtları veri kaybı olmadan `persistentProfile` + `activeCivilization` (`LegacyWorld_1` + yeni `Civ_<GUID>`) altına sarılır; tekrarlı çalıştırma idempotenttir.
  2. **Atomik Geçiş & `transitionId` Idempotency (`WorldSessionService` + `CommitCivilizationTransition`):** Yeni Dünya işlemi sırasında `EconomyService.LockPlayer` + `PassiveIncomeService.FlushNow/CleanupPlayer` + `requireSession` + autosave duraklatması uygulanır; adapter/teleport hatasında yerel kilitler geri alınarak mevcut medeniyet kayıpsız korunur. Tek `UpdateAsync` içinde `sessionId`, `saveRevision` ve `lastTransitionId ~= transitionId` doğrulanır; belirsiz DataStore hatasında sonraki deneme `QueryPersistedTransitionId` ile gerçek durumu kontrol eder.
  3. **Çevrim Dışı Ekonomi Sınırı:** Offline `Gold` kapalı, `ALLOW_DEPLETABLE = false` korunur; offline `Food` kazancı `lastOfflineRewardedAt` + `lastOfflineCivRunId` ile aynı dönem için en fazla bir kez verilir ve eski medeniyetten yeni medeniyete taşınmaz.
  4. **Merge Kilit Kancası:** `BuildingService.SetMergeCountProvider(PlayerStateService.GetMergeCount)` ile döngüsel `require` açılmadan gerçek `MergeCount` kontrolü bağlandı; `"Merge"` geçiş nedeni W6'da sunucuda reddedilir ve M1 için ayrılmıştır.

## DEC-026: W6.3 Geçiş Güvenliği (`Unknown` Kurtarma, Oyuncu Bazlı Dondurma & Atomik Offline İşareti)
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Üçlü Commit Sonucu & Önbelleksiz Doğrulama:** `PlayerStateService.CommitCivilizationTransition` sonucu `Committed | DefinitiveFailure | Unknown` olarak döner ve `UpdateAsync` içinde `sessionId`, `saveRevision`, `schemaVersion`, `expectedSourceCivId`, `expectedMergeCount` ve `lastTransitionId` alanlarını atomik doğrular. `Unknown` durumunda ekonomi kilitli kalır; `VerifyAuthoritativeRecord` (salt-okunur `UpdateAsync`) ile `GetAsync` önbelleği atlanarak gerçek sonuç kurtarılır.
  2. **Oyuncu Bazlı Tam Döngü Dondurma & `civGeneration`:** Geçiş sırasında yalnızca ilgili oyuncunun `EconomyService`, `PassiveIncomeService`, `UnitService` ve `CombatService` (asker/kule/mob hasarı) döngüleri dondurulur; ortak dünya ve diğer oyuncular çalışmaya devam eder. `UnitService.RecruitWorker` gecikmeli callback'i `civGeneration` kontrolüyle eski medeniyetten kalan eğitimleri sessizce düşürür.
  3. **Aynı Dünya `WorldRunId` Koruması & Başlangıç Eşitliği:** Aynı sunucudaki yerel yenilemede `WorldRunId` sabit tutulur, yalnızca `CivilizationRunId` yenilenir; başlangıç kaydı `1 Ev + 2 İşçi` ile canlı başlatma çıktısıyla birebir eşleştirilir.
  4. **Atomik Offline Food Damgası:** `LoadPlayer` içindeki `UpdateAsync` offline Food ödülünü hesapladığı anda `lastOfflineRewardedAt` ve `lastOfflineCivRunId` alanlarını aynı yazmada kaydeder; autosave öncesi sunucu çökmesinde mükerrer offline Food alınamaz.

## DEC-027: M1 İlk Merge (`0 → 1`), `MergeService`, `Stable`, `Cavalry` & `MiningSpeed`
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Atomik Merge Koordinasyonu (`MergeService`):** Ayrı kayıt motoru yazılmadı; `MergeService`, `Config.MERGE_TIERS[1]` gereksinimlerini sunucuda değerlendirip `WorldSessionService.ExecuteMergeTransition` üzerinden tek `UpdateAsync` ile `MergeCount + 1`, `permanentUnlocks` ve yeni `ActiveCivilization` yazar. Commit sonrası yerel başlatma hatasında DataStore geri alınmaz; kaydedilmiş yeni medeniyetten kurtarılır.
  2. **Birleşik Sunucu Erişim Kontrolü & Üretim Güvenliği:** Köy (`Stable`), açık dünya (`ArcherTower`), veri odaklı `TrainSoldier` (geçersiz asker türünü sessizce `Infantry` yapmaz) ve `SkillService` (`MiningSpeed`) tek yetkili `MergeCount` kontrolünden geçer. `ALLOW_ARCHER_TOWER = false`, `ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false` üretimde kapalı tutulur; Studio regresyonları için yalnızca `RunService:IsStudio()` altında çalışan izole `STUDIO_TEST_UNLOCK_BYPASS` kullanılır.
  3. **Eski Kayıt Koruması:** Normal oynanışta yeni `Archer` ve `ArcherTower` `Merge 2` gerektirir; ancak mevcut medeniyetlerde kayıtlı eski okçu ve kuleler migration veya reload sırasında asla silinmez.

## DEC-028: G5.0 Birleşik `ContentCatalog`, Sıkı RNG Güvenliği & Zorunlu `expectedSourceCivId`
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Tek Katalog Kaynağı (`ContentCatalog.luau`):** `KeepVariant`, `King`, `WorkerVariant`, `Weapon`, `Armor`, 7 nadirlik kademesi (`Common..Secret`), RNG tabloları (`TABLES`) ve saf `ComputeTableOdds`/`PickWeightedEntry` fonksiyonları `ReplicatedStorage/Shared/ContentCatalog.luau` altında birleştirildi; `Config.RNG` geriye uyumlu köprü olarak korundu.
  2. **Ön Harcama Tablo Doğrulaması & Sıkı `requestId`:** `RNGService.ValidateTableDef` harcama öncesi boş/hatalı/wrong-category/`NaN`/`Inf`/`LootOnly`/devre dışı tabloları ve geçersiz para birimlerini (`Config.CURRENCIES` dizisinden üretilen `VALID_CURRENCIES` kümesiyle) reddeder. `RollTable` `1..64` karakterlik benzersiz `requestId` zorunlu kılar, `tableId:civGen:requestId` ile tekilleştirir ve `rollLocks` kilidini `pcall` garantisiyle serbest bırakır.
  3. **Bilinmeyen Koleksiyon Koruması & Evrensel Shard Açma:** Kaydedilmiş bilinmeyen veya devre dışı koleksiyon kimlikleri yükleme/kaydetmede korunur; `UnlockWithShards` tüm katalog kategorilerinde çalışır.
  4. **M1 Regresyon Düzeltmesi:** `MergeService.RequestMerge` için `expectedSourceCivId` zorunlu hale getirildi; boş veya eski medeniyet kimliği reddedilir.

## DEC-029: G5.1 Kral Koleksiyonu, Güvenli Köy Değişimi & Pasif Altın Ön-Temizleme
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Kalıcı `activeKing` & Ekipman Bağımsızlığı:** `persistentProfile.rng.activeKing` (varsayılan `"VillageKing"`) kalıcı profilde saklanır. Kral değişimi mevcut silah/zırh ekipmanını sıfırlamaz ve hasarlı Kralı asla iyileştirmez (`hp = math.min(hp, maxHp)`).
  2. **Güvenli Köy & `FlushNow` Sıralaması:** `EquipKing` Remote'u `requireSession` ve `KingService.IsKingInSafeVillage` kontrollerinden sonra, yeni Kralı atamadan hemen önce `PassiveIncomeService.FlushNow(player)` çağırır; böylece `MerchantKing` (`+%15` pasif Altın) geriye dönük Altın sıçraması yaratmaz.
  3. **İstiflenmeyen Asker Hasar Güncellemesi:** `CombatService.RefreshSoldierStats(player)` yaşayan askerlerin hasarını `ModifierService.GetSoldierDamage` üzerinden yeniden hesaplar; tekrarlı Kral değişimlerinde bonuslar istiflenmez.

## DEC-030: G5.2 İşçi Koleksiyonu, İşçi-Bazlı Modifier İzolasyonu & Bağımsız `CollectionUI`
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Ücretsiz NPC Yok & Veri Odaklı Yetiştirme:** `WorkerBanner` veya Shard açımı yalnızca kalıcı koleksiyon kilidini açar; ücretsiz NPC doğurmaz. `UnitService.RecruitWorker(player, variantId?)` sahiplik, `MergeCount`, `popCap` ve `recruitCost` doğrular; gecikmeli eğitim callback'i `civGeneration` kontrolüyle eski medeniyetten kalan eğitimleri engeller.
  2. **İşçi-Bazlı Toplamsal Modifier & Fiziksel Tavan:** `ModifierService.GetWorkerGatherTime(player, resType, workerVariantId?)` ve `GetWorkerCarryCapacity` her işçiyi kendi `workerVariantId` değerine göre hesaplar (`Skill + King + WorkerVariant`, `[0, 2.5]` tavanı, Odun `>=0.6 sn`, Taş/Gıda `>=0.8 sn`); `ExpertMiner` odunda `+0` verir.
  3. **Kamp Uzman Önceliği & Köy Atama Temizliği:** `CampAdjustWorker` boşta eşleşen uzmanı önceliklendirir (manuel RTS emirlerine dokunmaz). `UnitService.AssignWorker` ile açık köy kaynağı (`Tree_1`/`Rock_1`/`Farm_1`) atandığında uzak kamp bağlantısı (`assignedCampId`/`dropoffWorldPos`) temizlenerek teslimatın Ana Kale'ye dönmesi garanti edilir.
  4. **Bağımsız Arayüz (`CollectionUI.luau`):** Sahte sekme eklenmeden yalnızca 4 gerçek sekme (`Krallar`, `Ana Bina`, `İşçiler`, `Ekipman`) ve `WorkerPanel` varyant seçicisi eklendi.

## DEC-031: G5.2.1 Transactional RNG Rollback, `CivilizationRunId` Bağlama & W4 Regresyon Denetimi
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Atomik Geri Alma (Rollback):** `RNGService.RollTable` harcama (`spent = true`) ile tamamlama (`committed = true`) arasında oluşan herhangi bir hata veya boş seçimde `st.shards`, `st.collection[id]` ve `EconomyService.AddResources(player, tbl.cost)` ile tam geri alma uygular; `UnlockWithShards` da `pcall` geri alma + zorunlu `requestId` (`1..64` karakter) ile korunur.
  2. **Kaynak `CivilizationRunId` Doğrulaması & İstemci İzolasyonu:** Tüm RNG ve Shard Remote çağrıları kaynak `CivilizationRunId` doğrular ve dedup anahtarını `scope:civRunId:requestId` ile kurar; istemciden `rngFn`, maliyet, nadirlik veya sonuç parametresi asla kabul edilmez.
  3. **Seçilebilir Havuz Oran Politikası:** Açık tablo içindeki kilitli veya devre dışı içerikler hem `ContentCatalog.ComputeTableOdds(tableId, { mergeCount })` hem `PickWeightedEntry` havuzundan elenir; kilitli tablolar ön-harcama reddedilir.
  4. **W4 21/21 vs 20/20 Denetimi:** `runW4VerifySuite` içinde 20 boolean test + 1 sayısal tanılama alanı (`T17_guardsSavedAndReloaded = 2`) bulunur; önceki rapor tüm anahtarları (`21`), G5 raporu yalnızca boolean testleri (`20`) saymıştır. Hiçbir test kaldırılmamıştır.

## DEC-032: G5.3 Asker Varyant Koleksiyonu (`InfantryBanner`, `CavalryBanner`) & Maliyet Sırası
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Temel Sınıf / Varyant Ayrımı:** `SoldierRecord` üzerinde `unitType` (`Infantry | Cavalry | Archer`) ve `soldierVariantId` ayrı tutulur; açık geçersiz veya temel sınıfla uyumsuz `variantId` asla sessizce standart varyanta düşürülmez.
  2. **Eğitim Maliyeti Bileşimi:** `EffectiveCost = max(1, round(BaseCost × KeepSoldierCostMult × VariantTrainingCostMultiplier))` sırası belirlenip `ModifierService.GetSoldierTrainingCost` içine sabitlendi.
  3. **Sınırlandırılmış Modifier & İyileştirme Engeli:** `GetSoldierEffectiveStats` hasarı `[0.5, 3.0]`, canı `[0.5, 3.0]`, hareket hızını `[0.5, 2.5]` çarpanlarıyla sınırlar; `CombatService.RefreshSoldierStats` Kral değişiminde varyant bonusunu korur, istiflemez ve asla can iyileştirmez. `Archer` eski kayıtları silinmez; yeni `Archer` varyantları kapsam dışı bırakıldı.

## DEC-033: G5.4 Bina Varyant Koleksiyonu, Kapsamlı İzolasyon & Responsive `TopActionBar`
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Ortak Kapasite & Tek Seferlik Nüfus Bonusu:** Tüm Ev varyantları (`StandardHouse..RoyalHouse`) tek ortak `HouseCapacity` sınırını paylaşır; varyant nüfus bonusu bina seviyesinden bağımsız yalnızca bir kez eklenir (`basePop × level + variantPop`).
  2. **Dar Kapsamlı Pasif Altın & Kamp Bonusları:** Ev pasif Altın bonusu yalnızca o evin temel gelirini artırır; `Expanded*Camp` yalnızca o fiziksel kampın işçi kapasitesini (+1) artırır (global nüfusu etkilemez); `Master*Camp` toplama hızı yalnızca o kampa `autoEnabled = true` bağlı işçilere uygulanır. `FlushNow` canlı oyuncu inşa/yükseltme Remote'larında (`Bootstrap.server.luau`) çağrılarak `P2-T14` deterministik testleri korunur.
  3. **Üst Bar Taşma Düzeltmesi (`TopActionBar`):** 7 üst-sağ HUD butonu `UIListLayout` (sağa hizalı, `4px` boşluk) içine alınarak sabit `790px` genişlik `606px`'e düşürüldü; mevcut tüm buton kimlikleri (`Name`) korundu.

## DEC-034: M2.0 Çok Seviyeli Merge İlerlemesi, `recentTransitionIds` & Veri Odaklı Merge Arayüzü
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Mevcut Geçiş Motorunun Yeniden Kullanımı:** `Config.MERGE_TIERS[2]` tanımlandı; `MergeService.evaluateTier` bina (`requiredBuildings`), kamp türü (`minPlacedCampsByType`, `pendingPlacement` hariç) ve yaşayan asker sınıfı (`requiredLivingSoldiers`, tüm varyantları kapsar) gereksinimlerini veri odaklı değerlendirir. `Merge 3` tanımsız bırakılarak erişim kapatıldı.
  2. **Çoklu Merge `transitionId` Yeniden Kullanım Koruması:** `PlayerStateService` son `12` işlenmiş geçiş kimliğini (`recentTransitionIds`) DataStore'da saklayarak Merge 1'e ait eski bir `transitionId`'nin `NewWorld` veya yeniden giriş sonrasında bile Merge 2 için tekrar kullanılmasını engeller.
  3. **Veri Odaklı `MergePanel` & `ConfirmMergeModal`:** M1'e özgü sabit metinler (`M1 Maksimum`, `Merge 2 Yakında`, sabit açılım listesi) kaldırıldı; başlık, gereksinim listesi, açılacaklar ve maksimum seviye mesajları tamamen `MergeService.GetSummary` üzerinden üretilir.

## DEC-035: M2.1 `ArcheryRange`, Sınırlı Raycast Görüş Hattı (LoS) & Doğal Merge 2 Kule Erişimi
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **`ArcheryRange` & Eski Kayıt Koruması:** `Archer.requiredBuilding = "ArcheryRange"` (`2×2`, `120W+80S`, `maxCount=1`, `+4` ordu kapasitesi, `MinMerge=2`) yapıldı; `CombatService.InitPlayer` eski kayıtlı `Archer` birimlerini silmeden yükler, yeni kural yalnızca `TrainSoldier` sırasında uygulanır.
  2. **Açık Görüş Hattı (LoS) Kuralı:** `CombatService.HasRangedLineOfSight` yalnızca menzilli askerler (`range > 10`) menzil içindeyken sınırlı `workspace:Raycast` (`RespectCanCollide = true`) çalıştırır. Katı köy binaları, açık dünya kampları, savunma kuleleri ve katı engeller atışı keser; dost/düşman NPC'ler, oyuncu karakterleri, hedef modelin kendisi ve doğal kaynak serpintileri (`SharedResources`, `Plots/*/Resources`) atışı kesmez. Görsel iz mevcut `onTowerShotCallback` ışınını (sıfır fizik) yeniden kullanır.
  3. **Prototip Bypass Olmadan `ArcherTower`:** `ALLOW_ARCHER_TOWER = false` ve `STUDIO_TEST_UNLOCK_BYPASS = false` kapalı tutuldu; `MergeCount >= 2` sunucu tarafında doğrudan `ArcherTower` kilidini açar.

## DEC-036: M2.2 Okçu/Kule RNG Varyantları, Saldırı Hızı Formülü & Military Skill Tree
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Veri Odaklı Varsayılan Varyant Eşleşmesi:** `ContentCatalog.GetDefaultSoldierVariant` ve `GetDefaultBuildingVariant` katalogdaki `isDefault = true` alanından otomatik tablo kurar; `StandardArcher` ve `StandardArcherTower` başlangıç koleksiyonuna eklenir (eğitim/inşa hâlâ `MinMerge = 2` kilidindedir) böylece Merge 2'de RNG zorunluluğu olmadan kullanılabilir.
  2. **Saldırı Aralığı & Tek Kaynaklı Modifier:** `EffectiveAttackInterval = BaseAttackInterval / clamp(1 + AttackSpeedBonus, 0.5, 3.0)` formülü hem asker (`GetSoldierEffectiveStats`) hem kule (`GetTowerEffectiveStats`) için tek kaynakta uygulanır; `Sharpshooter` (`-10%` hız → `0.944 sn`) gibi negatif bonuslar temiz yavaşlar.
  3. **Kule İzolasyonu & Dinamik Menzil Önizlemesi:** `DefenseRecord.buildingVariantId` `TryPlaceDefenseStructure`, `SerializeDefenses`, `InitDefenses`, `pendingPlacement` ve `CombatService` kule döngüsüne eklendi; her kule yalnızca kendi varyant istatistiğini kullanır ve ortak `ArcherTower` sınırını (`2/2`) paylaşır. `InputController` `rangePreviewPart` çapını seçili kule varyantının gerçek menziline (`WatchTower: 28.8` stud) göre ölçekler.
  4. **Military Skill Tree & Canlı Yenileme:** `ArcheryDamage` (yalnızca Okçu) ve `TowerEngineering` (yalnızca savunma kulesi) `MinMerge = 2` ile eklendi. `SkillService.SetOnSkillUpgraded` üzerinden `CombatService.RefreshSoldierStats` çağrılarak yaşayan okçular iyileştirme veya istifleme olmadan güncellenir.
  5. **Test Uyarlama Kaydı (Bölüm 21):** `M1-T08` canlı M2 yapılandırmasında eksik Merge 2 gereksinimi reddini (`nextMerge == 2, allMet == false`) VE izole M1-only fixture'da `maxTierReached == true` davranışını birlikte doğrulayacak şekilde uyarlandı; `RunW4VerifySuite` & `RunW4Perf60s` mock kurulumlarına M2.1 kuralı gereği `ArcheryRange` eklendi.

## DEC-037: M3.0 Merge 3 İlerlemesi & Fiziksel Savunma Yapısı Gereksinimi
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. `Config.MERGE_TIERS[3]` veri odaklı tanımlandı (`Merge 2 → 3`, `Merge 4` kapalı); `BuildingService.GetPlacedDefenseCountByType` yalnızca fiziksel (`pendingPlacement` olmayan) savunma kulelerini temel tür üzerinden sayar, böylece tüm `ArcherTower` varyantları sayılırken bekleyen kuleler gereksinimi karşılamaz.
  2. `M2_12_merge3Blocked` canlı M3 yapılandırmasında eksik Merge 3 gereksinimi reddini (`nextMerge == 3, allMet == false`) VE izole M2-only fixture'da `maxTierReached == true` davranışını birlikte doğrulayacak şekilde uyarlandı (`M3_06_merge4Blocked` yeni üst sınırı doğrular).

## DEC-038: M3.1 Ortak Sunucu Alan Hasarı, M2 Menzilli Düzeltmeleri & Kule Oturum Koruması
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Paylaşılan `ApplyAreaDamage`:** Hem `Mage` hem `MageTower` tek sunucu otoriteli `CombatService.ApplyAreaDamage` üzerinden çalışır (yeni Heartbeat/task yok). Hedef seçimi HP değişmeden önce yapılır, eşit mesafede `id` sırasıyla deterministiktir, `NaN`/`Inf`/negatif hasarlar reddedilir, katı engellerle ayrılmış ikincil hedefler LoS raycast ile dışlanır.
  2. **Menzil-Dışı Mob Tepkisi (`provokedChase`):** Hareketli saldırgan (`Soldier`/`King`) tarafından hasar alan mob güvenli köy dışında ve `leashRange` içindeyse saldırgana karşılık verir; sabit kuleler (`kind = "Tower"`) ayrı tutularak W5 kamp/kule yıkımı kapsam dışı bırakılır.
  3. **Kule LoS & Oturum Doğrulaması:** Kule LoS raycast'i kendi modelini dışlar (`sourceModel = tower.model`) ve `7.2` stud parapet yüksekliğinden başlar. `CombatService.SetSessionValidator` + `EconomyService.HasWallet` ile ayrılmış veya oturumu geçersiz oyuncuların kuleleri hasar ve ödül üretemez.

## DEC-039: M3.2 Büyücü/Büyü Kulesi Koleksiyonları, Military Skill Tree & Savunma Yoğunluğu Notu
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Durum Efekti Olmadan Varyantlar:** `MageBanner` & `MageTowerBanner` yalnızca mevcut toplamsal/sınırlı modifier'ları (`splashRadiusBonus`, `rangeBonus`, `attackSpeedBonus`, `damageBonus`) kullanır; yakma/dondurma/zincirleme efekt motoru eklenmedi.
  2. **Skill Kapsam Ayrımı:** `TowerEngineering` tüm savunma kulelerine (`ArcherTower` + `MageTower`), `ArcaneEngineering` yalnızca `MageTower`'a, `MagicMastery` yalnızca `Mage`'e, `ArcheryDamage` yalnızca `Archer`'a toplamsal olarak uygulanır.
  3. **Kapasite & Yoğunluk Notu:** `MageTower` (`maks 2`) ile `ArcherTower` (`maks 2`) ayrı temel kapasiteler kullanır (aynı türün varyantları kendi kapasitesini paylaşır); ileride küresel savunma kulesi limiti ihtiyacı `TEST_BACKLOG.md`'ye kaydedildi.
  4. **Offline Doğrulama Politikası:** M3'te Studio Play başlatılmadı; `rojo build`, statik taramalar ve Python offline 10k RNG/AoE/DPS analizleri çalıştırılıp tüm Studio Play testleri `docs/TEST_BACKLOG.md`'ye kaydedildi.

## DEC-040: G6.0 Kral Yetenekleri, Kalıcı XP/Level & `CombatContext` İzolasyonu
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Sunucu Otoriteli Yetenekler & AoE Paylaşımı:** `Config.KING_ABILITIES` (`BasicAttack`, `HeavyAttack`, `Dash`, `AreaStrike`, `Guard`) tamamen sunucu otoritelidir. `AreaStrike` yeni savaş motoru yerine doğrudan M3 `CombatService.ApplyAreaDamage` ve ortak `CombatService.SelectAreaSecondaryTargets` seçicisini kullanır.
  2. **Kalıcı Seviye & Sınırlı Bonus:** `PersistentProfile.playerXP` geriye uyumlu olarak Schema v7'ye eklendi; seviye bonusu temel kral hasarı ve maksimum cana `+%0.5/seviye` (üst sınır `%25`) uygulanır. Yalnızca aktif kral öldürmesi ve Encounter'lar XP verir; asker/kule öldürmeleri sınırsız pasif XP üretmez.
  3. **Savaş Bağlamı & Güvenli İyileşme Politikası:** `KingService.GetWorldPosition` Encounter içindeyken `nil` dönerek açık dünya mob aggro'sunu tamamen keser. Ücretsiz tam iyileştirme yapılmaz; yalnızca açık dünya güvenli köyünde `5 HP/sn` sınırlı iyileşme tanımlıdır.

## DEC-041: G6.1–G6.2 Ortak `EncounterService`, İzole Arena Slotları, Boss Yetenekleri & Savaş Kulesi
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **Fiziksel İzolasyon (Cross-Server Olmadan):** `EncounterCatalog.ARENA` açık dünya `[-180, 180]` sınırları dışında `4` katı duvarlı arena slotu (`X = 480 + (slot-1)*120`) tahsis eder; `NavigationService` açık dünya sınırları değişmez, `CameraController` yalnızca kral arenadayken (`X > 250`) takibi açar.
  2. **Veri Odaklı Ortak Boss Yetenekleri:** `GroundSlam` (`1 sn` uyarı, `6 stud`, `18` hasar, `8 sn` CD, darbe anında canlı kral konumu kontrolü) ve `Enrage50` (`%50` HP altında tek seferlik güçlenme) hem `BanditLeader` hem `TowerGuardian` için tek paylaşılan motorla çalışır.
  3. **Başlangıç Ekipmanı Solo Oynanabilirliği (Bölüm 8):** Analitik kontrol sonrası başlangıç ekipmanlı solo oyuncunun aynı karede 4 düşmandan eşzamanlı darbe almaması için `BanditHideout` Aşama 1–2 spawn mesafeleri kademelendirildi ve düşman açılış saldırı zamanlayıcıları (`0.6 + (idx-1)*0.45 sn`) ayrıştırıldı.
  4. **Merge/NewWorld Çakışma Koruması:** `WorldSessionService.SetActiveEncounterChecker` ile aktif karşılaşma sürerken `NewWorld` ve `Merge` reddedilir.

## DEC-042: G6.3 Ödül Güvenliği, Kalıcılık Sınırları & Shard Arbitrajı Notu
- **Tarih:** 2026-12-07
- **Kararlar:**
  1. **İdempotent Ödül & Kalıcı Cooldown:** `PersistentProfile` geriye uyumlu olarak `highestTowerFloor`, `encounterFirstClears`, `recentRewardIds` (son `32` ödül kimliği) ve `encounterCooldowns` (`os.time() + 120`) alanlarıyla genişletildi. Encounter düşmanları açık dünya ganimeti düşürmez; tamamlama ödülü yalnızca `RewardPending → Rewarded` yolundan oturum, `CivilizationRunId`/`civGen` ve `rewardId` doğrulamasıyla tek kez verilir.
  2. **Kalıcılık Sınırı (Açık Risk):** Tamamlama sonrası tek oyuncu kaydına mevcut `PlayerStateService.SavePlayer(player, false)` (`UpdateAsync`) tetiklenir. `UpdateAsync` dönmeden hemen önce sunucu ani çökmesi durumunda bellekte verilen ödül ile DataStore kaydı arasında dar bir tutarsızlık penceresi teorik olarak kalır; büyük yeni transaction motoru yazılmadı ve tüm üretim güvenlik bayrakları (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS`) kapalı tutuldu.
  3. **Shard Arbitrajı Denge Notu:** Geçici değerlerle `BanditHideout` tekrarı `15 Shard / ~2.5 dk` (`~6.0 Shard/dk`), `BattleTower` tekrarı `5 Shard / ~2.75 dk` (`~1.82 Shard/dk`) üretmektedir. Sonraki denge revizyonunda `BanditHideout` tekrar Shard miktarı (ör. ilk temizleme `15`, tekrar `5–8`) canlı veriye göre gözden geçirilmelidir.

## DEC-043: G6.4 Encounter Ödül Geri Alma, Deterministik Ganimet & Ayrı Üretim Kapısı
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Ayrı Üretim Kapısı:** `Config.WORLD_SESSION.ALLOW_ENCOUNTERS_IN_PROD = false` eklendi; Encounter erişimi artık Merge/NewWorld bayraklarına dolaylı güvenmek yerine doğrudan `EncounterService.IsEncountersAllowed()` ile sunucuda kapatılır.
  2. **Deterministik Ganimet & Geri Alma:** `RNGService.PreviewMobLoot` / `ApplyPreRolledLoot` ile ganimet seçimi `rewardId` bazında önbelleğe alınır (tekrar denemede yeniden zar atılmaz); kısmi hatada cüzdan, profil ve RNG durumu tamamen geri alınır ve `rewardId` işlenmiş sayılmaz.
  3. **Kayıt Doğrulaması & Cooldown Kapanışı:** `SavePlayer` başarısız/belirsiz olursa `VerifyAuthoritativeRecord` ile kontrol edilir; doğrulanmadan `"Rewarded"` bildirilmez (`"RewardPending"` kalır). Kule kat ödülü kazanıldığında erken çıkış, ölüm ve bağlantı kopması dahil tüm çıkışlarda `120 sn` cooldown uygulanır.
  4. **Çözülemeyen Kalıcılık Riski:** Büyük dağıtık transaction motoru eklenmedi; `SavePlayer` (`UpdateAsync`) çağrısı tamamlanmadan anlık sunucu çökmesinde bellekte verilen geçici kaynaklarla DataStore arasında tutarsızlık riski nedeniyle `ALLOW_ENCOUNTERS_IN_PROD = false` korunur.

## DEC-044: G7.0–G7.3 Veri Odaklı Kaynak Kataloğu, Ticaret Merkezi, Demir Çağı & Üretim Zinciri
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Birleşik `MinAge + MinMerge` & Genel Kaynaklar:** `Config.RESOURCES` + genel `EconomyService` (`Wood`, `Stone`, `Food`, `Gold`, `IronOre`, `Iron`) eski kayıtlarla geriye uyumludur (`0` varsayılan). `BuildingService`, `SkillService`, `RNGService` ve `ResourceService` `minAge` ve `minMerge` birlikte tanımlandığında ikisini de doğrular.
  2. **Çakışmasız `IronMine` Konumu:** `[-72, 72] × [-168, -114]` kuzey koridoru 4 plot, korunan yollar, `SharedForest`, `SharedQuarry` ve Encounter arenalarıyla sıfır çakışmalı ve mevcut `[-180, +180]` navigasyon sınırları içindedir.
  3. **Madencilik Bonus Kapsamı:** `MiningSpeed`, `IronExtraction`, `MinerKing`/`RoyalKing` ve `ExpertMiner`/`MasterWorker` `IronOre`'a uygulanır; odunculuk bonusları (`WoodGatherSpeed`, `ForestKing`, `SwiftLumberjack`) kesinlikle dışlanır.
  4. **Döngüsüz Açılım & Arbitraj:** Çağ 3, `IronMiningCamp`, `IronSmelter` ve `IronExtraction` Demir/Cevher gerektirmez; `Market` (`buy = 2× sell`) ve `SmeltIron` (`6.40G` girdi alımı → `2.00G` Demir satışı) sıfır sonsuz Altın arbitrajı üretir. `ProductionService` tek merkezi `0.5 sn` döngüyle çalışır, offline işlenmiş üretim kapalıdır ve eski medeniyet callback'leri `sourceCivRunId`/`civGen` ile reddedilir.

## DEC-045: G8.0 `ProductionService` `OutputPending` Güvenliği & `SocialService`
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Doğrulanmış Üretim Teslimatı:** `ProductionService.stepPlayerJobs` içinde `EconomyService.AddResources` başarısız olursa üretim `Completed` yapılmaz; `OutputPending` durumuna geçer, `pendingOutputs` kalıcı snapshot'ta cüzdanla birlikte saklanır, girdiler tekrar tüketilmez, yeni döngü başlamaz ve `deliveredJobIds` tekilleştirmesiyle mükerrer teslim engellenir.
  2. **Açık Koleksiyon Oranı & Keyfi `PowerScore` Reddi:** `ContentCatalog.ComputeCollectionCompletion` yalnızca etkin (`enabled ~= false`) ve oyuncunun mevcut `mergeCount`/`age` erişimine açık içerikleri sayar. `SocialService` 10 karşılaştırma kategorisini ayrı tutar; tek keyfi `PowerScore`, küresel leaderboard veya ayrı hesap sistemi oluşturulmaz.
  3. **Davet Güvenliği:** 30 sn süreli, 5 sn anti-spam bekleme süreli, `CivilizationRunId` bağlı davetler atomik tek-kabul geçişiyle (`Pending → Accepted`) mükerrer düello oluşumunu engeller.

## DEC-046: G8.1 Stratejik Bölgeler, Çalışma Zamanı Kalıcılığı & 4 Oyunculu `IronMine` Analizi
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Çakışmasız Köşe Yerleşimi & Sıkı Kapsam:** 4 karakol (`±138, ±114`, yarıçap `18`) tüm güvenli plotlar, yollar, ortak kaynak bölgeleri ve arenalarla sıfır çakışmalıdır. `TerritoryService` bonusu her karakol için en fazla bir kez uygulanır, `TradeOutpost` öncesi `PassiveIncomeService.FlushNow` ve sonrasında `CombatService.RefreshSoldierStats` çağrılır, `MilitaryOutpost` Dungeon ve PvP arena snapshot'larından hariç tutulur.
  2. **Muhafız Karşılıklı Dışlama & Terk Edilme:** Bir asker aynı anda kamp muhafızı ve bölge muhafızı olamaz. Bölgede `0` atanmış canlı muhafız kaldığında `30 sn` terk edilme sayacı işler; süre dolunca sahiplik düşer, bonus kalkar ve PvE `TerritoryGuard` dalgası yeniden doğar.
  3. **Ortak Dünya Kalıcılığı Sınırı (Bölüm 11):** Bölge sahipliği çalışma zamanı (`WorldRunId`/`CivilizationRunId`) verisidir ve kalıcı koleksiyona yazılmaz; sunucu kapanınca bölge sahipliğinin geri yüklenmesi henüz garanti edilmez.
  4. **4 Oyunculu `IronMine` Talep Analizi (Bölüm 12):** Teorik bölgesel arz `~120 IronOre/dk` iken `4` gelişmiş `IronSmelter` (`SmeltingEfficiency Lv.5`) tek oyuncuda `108 IronOre/dk` (`%90`), `4` gelişmiş oyuncuda `432 IronOre/dk` (`3.60×` arz) talep eder (gerçek yürüyüş/toplama/respawn sapmaları oranı değiştirebilir). Kaynak erişimi karakol sahipliğiyle kısıtlanmaz; oyuncu sayısına bağlı düğüm arzı veya ek demir bölgesi sonraki denge geçişine kaydedildi.

## DEC-047: G8.2 Karşılıklı Onaylı Kayıpsız Düellolar, `ALLOW_PVP_IN_PROD = false` & 8v8 Denge Notu
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Sıkı Rıza & Üretim Kapısı:** `Config.WORLD_SESSION.ALLOW_PVP_IN_PROD = false` açık sunucu bayrağı eklendi; açık dünyada PvP tamamen kapalıdır. Düellolar yalnızca `SocialService` karşılıklı kabulüyle `Z = 200` üzerindeki 4 izole arenada geçici asker kopyalarıyla oynanır.
  2. **Arena Stat Kapsamı & Sıfır Ekonomik Ödül:** Düello snapshot'ları açık dünya bölge bonuslarını hariç tutar; kalıcı koleksiyon (aktif Kral, `SoldierVariant`) ve aktif medeniyet askeri yeteneklerini (`ArcheryDamage`, `MagicMastery`) korur. Ekonomik PvP ödülü yoktur; yalnızca `PersistentProfile.duelStats` (`wins/losses/draws`) tekil kaydedilir.
  3. **8v8 Denge Bulgusu (Bölüm 27):** Offline Python simülasyonunda eşit birim slotu (`8v8`) nedeniyle yüksek canlı/hızlı `Cavalry` (`140 HP, 16 hız`) tek başına tüm diğer temel sınıflara karşı baskın çıkmıştır (`8×Cav` vs `8×Inf`/`8×Arc`/`8×Mage`/`2-2-2-2` %50–74 kalan canla kazandı). İleride düello puan/maliyet bütçesi veya sınıf karşıtlığı değerlendirilmelidir.

## DEC-048: G8.3 `StoneGolem` Dünya Bossu, `ALLOW_WORLD_BOSSES_IN_PROD = false` & Ödül İzolasyonu
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **PvE İzolasyonu & Sıfırlama Politikası:** `Config.WORLD_SESSION.ALLOW_WORLD_BOSSES_IN_PROD = false` eklendi. `StoneGolem` (`(0, 0.5, 144)`, `2500 HP`) `CombatService.mobs` dışında yönetildiğinden sabit savunma kuleleri hedefleyemez ve normal mob son-vuruş ödülü/XP'si tetiklenmez. `20 sn` savaş dışı kalınca boss tam cana döner ve mevcut katkı defteri temizlenir.
  2. **Katkı, Havuz Tavanı & Aktif Kral XP:** Overkill katkıya sayılmaz; `%5` altı veya uygunsuz oyuncuların payı dağıtılmadan kalır; `math.floor` + kalan havuz tavanı ile 1.000 rastgele bölünmede havuz aşımı `0` olarak doğrulanmıştır. `XP` yalnızca `ActiveKingDamage / totalEffectiveDamage` oranından hesaplanır; otomatik asker savaşı `0 XP` üretir.
  3. **Tek-Oyuncu Yetkili Ödül Yerleşimi:** Her oyuncunun ödülü kendi yetkili kayıt bağlamında G6.4 geri alma + `SavePlayer`/`VerifyAuthoritativeRecord` kalıbıyla işlenir; bir oyuncunun kayıt hatası diğer oyuncuları geri almaz. Ani sunucu çökmesindeki dar kalıcılık penceresi nedeniyle `ALLOW_WORLD_BOSSES_IN_PROD = false` korunur.

## DEC-049: G9.2 Teknik Onarımları & G9.3 Yönetim Mekanikleri Politikaları
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Dünya Bossu Kimliği & Ödül/Düello Dedup İzolasyonu (`F01`, `F05`, `F09`):** `WorldBossService` her spawn/respawn için GUID tabanlı benzersiz `bossSpawnId` üretir (`rewardId = WorldBoss:<bossSpawnId>:<uid>`). `PlayerStateService` düello tekilleştirmesini ekonomik `recentRewardIds` halkasından ayırarak ayrı `recentDuelIds` (`32`) halkasında tutar. `EncounterService` ve `WorldBossService` `settlementInProgress` / `pendingPersistRewardIds` kilidiyle `WorldSessionService` geçişlerini durdurur ve sonraki başarılı `SavePlayer` sonrası `AddOnSaveSucceededListener` ile uzlaştırır (`IsSaveInProgress` geçişte de kontrol edilir).
  2. **Birleşik Dünya Bossu Asker Savaşı & Fiziksel Bölge Muhafızı (`F02`, `F03`, `F07`):** `WorldBossService.soldierAttackTimers` ve paralel asker döngüsü kaldırıldı; askerlerin Dünya Bossu saldırıları tamamen `CombatService` tek `attackTimer` / `"WorldBoss:<bossId>"` hedef hattından yürütülür (`Stop`/`HoldPosition` ve kamp/bölge muhafızları korunur, normal mob ganimeti tetiklenmez). `CombatService.GetAssignedTerritoryGuardCount` aktif oturum + güvenli köy dışı + fiziksel yarıçap (`flatDist <= guardRadius`) şartını zorunlu kılar.
  3. **Sıkı Üretim Bayrağı & Tam Oturum Dondurma (`F06`, `F08`, `F04`, `F11`, `F12`):** `7/7` üretim bayrağı `false` korunur; `SocialService` `SendDuelInvite`/`AcceptDuelInvite` başında `DuelService.IsPvPAllowed` sorar; `WorldBossService.Init` kapalıyken 3D model spawn etmez. `KingService.SetPlayerFrozen` eklendi; `OnSessionLost` ve `TransitionUnknown` yalnızca ilgili oyuncunun tüm 10 servisini dondurur. `ProductionService` teslimat geçmişi `64`'lük FIFO halkaya + bina bazlı `lastDeliveredJobId`/`jobSeq` takibine sınırlandı; `TradeService.CleanupPlayer` medeniyet değişimine bağlandı; `EquipItem` ve `KingMoveInput` sıkı doğrulama/hız sınırına alındı.
  4. **Yönetim Mekanikleri Kuralları (`G9.3-A/B/C`):**
     - **Bina Yıkma (`TryDemolishBuilding`):** `Keep` kesinlikle yasak; köy binaları, kamplar ve kuleler `0` kaynak iadesi, açık onay (`confirmed == true`), `requestId` dedup, `expectedSourceCivId`, nüfus/ordu/aktif-üretim korumaları ve `PassiveIncomeService.FlushNow` ile yıkılır; kalıcı varyant koleksiyonu korunur.
     - **Köy Binası Taşıma (`TryMoveBuilding`):** Yalnızca normal köy binaları (`Keep`/kamp/kule/aktif eritme hariç) `0` maliyetle atomik (`PlotService.MoveCells`) taşınır; `id`, `buildingVariantId` ve `level` korunur.
     - **İşçi & Asker Terhis (`DismissWorker`, `DismissSoldier`):** `0` iade; işçide son kalan işçi (`#workers <= 1`) geçici yumuşak-kilit tabanı ve `carryAmount > 0` koruması; askerde aktif savaş (`Fighting`/`GuardChasing`/mob hedefi) koruması ve Düello snapshot izolasyonu; kalıcı varyant koleksiyonu korunur.

## DEC-050: G9.4 Collection-Based RNG Arena (`CollectionArena`) & Ortak `DuelService` Mimarisi
- **Tarih:** 2026-12-08
- **Kararlar:**
  1. **Ortak Altyapı & Geriye Uyumlu Mod Ayrımı:** Yeni bağımsız savaş motoru yazılmadı; mevcut `DuelService` (`ArmyDuel` varsayılan + `CollectionArena`) ve `SocialService` (davet anında kilitlenen değiştirilemez `gameMode`) veri odaklı genişletildi.
  2. **Çift Üretim Güvenlik Kapısı:** `Config.WORLD_SESSION.ALLOW_RNG_ARENA_IN_PROD = false` eklendi (`8/8` prod bayrağı `false`). `CollectionArena` erişimi hem `ALLOW_PVP_IN_PROD` hem `ALLOW_RNG_ARENA_IN_PROD` gerektirir; davet gönderme, kabul, takım seçimi, komut ve savaş adımında tek ortak `DuelService.IsModeAllowed` uygulanır.
  3. **Koleksiyon Bütçesi & Normalize Stat Politikası:** `CollectionArena` gerçek asker veya askeri bina gerektirmez; kalıcı `SoldierVariant` koleksiyonundan (her varyantın kendi Merge/Age kilidine uyarak) `1..8` asker, tekrarlı varyant izni ve `100` puan bütçesiyle (`ContentCatalog.ComputeArenaCost`: `arenaCostOverride` veya `ceil(BaseClassPoints × RarityMultiplier)`) `0` Shard/koleksiyon tüketimiyle takım kurulur. `ModifierService.GetSoldierEffectiveStats(..., { normalizedArena = true })` yalnızca Temel Sınıf + SoldierVariant kullanır (Kral/Skill/Bölge/PlayerLevel/Keep/Dünya hariç); `ArmyDuel` ve açık dünya formülleri değişmez.
  4. **Ayrı Kalıcı İstatistik & Sıfır Ekonomik Ödül:** `PersistentProfile.arenaStats` (`arenaWins`, `arenaLosses`, `arenaDraws`, `arenaMatchesPlayed`) `duelStats`'tan ayrı saklanır ve Merge/NewWorld'de korunur; mod-bağlı anahtarlar (`CollectionArena:<runId>`) yalnızca `recentDuelIds` halkasına yazılır (ekonomik `recentRewardIds` hiç etkilenmez). Ekonomik Arena ödülü yoktur (`F05` riski genişletilmez); Elo/MMR/dereceli sezon kapsam dışıdır.
  5. **Hazırlık Gizliliği & Başlangıç Doğrulaması:** `Preparing` aşamasında rakibin onaylanmamış/seçili takım kompozisyonu ve birim sayısı istemciye gönderilmez; her iki taraf onayladığında savaş başlamadan önce oturum, mod erişimi, medeniyet ve takım geçerliliği yeniden doğrulanır.
