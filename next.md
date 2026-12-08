# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-08  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **V0.3 Checkpoint & Development Freeze (`v0.3-mechanics-baseline` @ `24797e1`).** G9.4 Collection-Based RNG Arena kodlama aşaması tamamlandı ve kabul edildi. **G9.5 ve sonraki V0.3 aşamaları ertelendi.** Canlı çalışma zamanı doğrulamaları (`TEST_BACKLOG.md`) bekliyor (**`RuntimeVerificationPending`**). **V0.4 tasarım revizyonu kullanıcı tarafından hazırlanıyor; yeni uygulama planı henüz onaylanmadı.** Mevcut oyun kaynak kodu donduruldu, teknik bulgular/testler/denge backlog'u korundu ve tüm üretim güvenlik bayrakları (`8/8` + `ALLOW_DEPLETABLE`) kapalı (`false`).

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 36 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `ContentCatalog.luau` — Birleşik veri odaklı içerik kataloğu (M3 `MageBanner`/`MageTowerBanner` dahil).
  - `EncounterCatalog.luau` — G6 izole arena slotları (`4`), `Bandit`/`EliteBandit`/`BanditLeader`/`TowerGuardian`, ortak `BOSS_ABILITIES` (`GroundSlam`, `Enrage50`), `BanditHideout` ve 5 katlı `BattleTower`.
  - `RecipeCatalog.luau` — G7.2 veri odaklı üretim tarifleri (`SmeltIron`) ve süre/hız sınırları.
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS`, `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3, `Barracks`, `Stable` 2×2 `MinMerge=1`, `ArcheryRange` 2×2 `MinMerge=2`, `LumberCamp`/`MiningCamp`, `ArcherTower` `MinMerge=2`), `PROTOTYPE_ACCESS` (`ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`), `WORLD_SESSION` (`ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`), `MERGE_TIERS[1..2]`, `CAMP_GUARD`, `CAMP_THREAT`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE`, `SOLDIER_TYPES` (`Infantry`, `Cavalry`, `Archer` → `ArcheryRange`), `ENEMIES`, `KING_COMBAT`, `RNG` (`ContentCatalog` köprüsü), `SKILL_CATEGORIES`, `SKILLS` (`MiningSpeed`, `ArcheryDamage`, `TowerEngineering` dahil).
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`).
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, `IsSessionActive` + `IsInitialized` + geçiş/Unknown kilidi korumalı Remote'lar (`RollTable`, `EquipKing`, `RecruitWorker(variantId?)`, `RequestMerge` dahil; `EquipKing` güvenli köy + `FlushNow` ön-temizleme), `120 sn` periyodik kayıt, `BindToClose`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`), `avoidSafePlots`, `FollowPath`, rota sayaçları.
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm`), `IsInsideAnyPlot`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli atomik `Wood/Stone/Food/Gold` cüzdanı, `LockPlayer`/`UnlockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree + `MergeCount` kilit doğrulaması (`MiningSpeed` dahil).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (Skill + Kral + işçi-bazlı `WorkerVariant` toplama/taşıma, Pasif Altın, Asker hasarı & kule kancaları).
  - `Services/BuildingService.luau` — Ana köy binaları (`House`, `Barracks`, `Stable` 2×2), açık dünya kampları (`GetPlacedCampCount`), savunma kuleleri ve birleşik sunucu `CheckUnlockAccess`.
  - `Services/PassiveIncomeService.luau` — Merkezi sunucu pasif altın döngüsü (`1.0 sn`), kesirli birikim, `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu (`workerBaseType`, `workerVariantId`), veri odaklı `RecruitWorker(player, variantId?)`, kamp uzman önceliği, köy atamasında uzak kamp temizliği, oyuncu bazlı dondurma, `civGeneration` bayat callback koruması, `WaitingForDropoff`.
  - `Services/CombatService.luau` — Veri odaklı `TrainSoldier` & `countsByType` (`Infantry`, `Cavalry`, `Archer`), istiflenmeyen `RefreshSoldierStats`, oyuncu bazlı dondurma, kamp muhafızları, `CampRaider`, merkezi kamp tehdidi & `ArcherTower` döngüsü.
  - `Services/KingService.luau` — 2.5D Playable King hareketi, toplama, savaş, `IsKingInSafeVillage` ve iyileştirmeden görsel güncelleyen `ApplyKingVariantVisual`.
  - `Services/RNGService.luau` — Sertleştirilmiş `RollTable` (`ValidateTableDef`, zorunlu `requestId`, `tableId:civGen:requestId` dedup, oturum/geçiş koruması), evrensel `UnlockWithShards`, `EquipKing`, bilinmeyen koleksiyon kimliği koruması.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 7` (`activeKing` + `savedWorkers[i].workerVariantId` dahil), `Committed | DefinitiveFailure | Unknown` atomik geçiş, salt-okunur `UpdateAsync` doğrulama, atomik offline Food damgası, `civGenerations`, `IdleKingdoms_Studio_V1` izolasyonu.
  - `Services/WorldSessionService.luau` — Mantıksal `WorldRunId` / `CivilizationRunId` koordinasyonu, oyuncu bazlı tam dondurma, `Unknown` & post-commit init kurtarması, ortak `NewWorld` & `ExecuteMergeTransition` hattı.
  - `Services/MergeService.luau` — Veri odaklı çok seviyeli Merge (`0 → 1 → 2 → 3`, `Merge 4` kapalı).
  - `Services/EncounterService.luau` — G6/G6.4 ortak Dungeon & BattleTower koordinasyonu, izole arena/düşman yaşam döngüsü, boss yetenekleri, geri almalı idempotent ödül güvenliği & `ALLOW_ENCOUNTERS_IN_PROD` kapısı.
  - `Services/TradeService.luau` — G7.1 Ticaret Merkezi (`Market`) sabit paket NPC alım/satım ve `requestId`/`civilizationRunId` dedup.
  - `Services/ProductionService.luau` — G7.2/G8.0 merkezi tarif işleme (`IronSmelter`), `OutputPending` doğrulanmış teslimat, duraklatma/devam, kalıcılık ve eski medeniyet koruması.
  - `Services/SocialService.luau` — G8.0 aktif sunucu oyuncuları, 10 ayrı karşılaştırma kategorisi ve 30 sn süreli düello davet sistemi.
  - `Services/TerritoryService.luau` — G8.1 4 stratejik karakol (`Forest/Mining/Trade/MilitaryOutpost`), PvE muhafızları, 20 sn fetih, 30 sn terk edilme ve bölge bonusları.
  - `Services/DuelService.luau` — G8.2 karşılıklı onaylı, kayıpsız, izole arena (`Z = 200`) ordu düelloları ve `ALLOW_PVP_IN_PROD = false` kapısı.
  - `Services/WorldBossService.luau` — G8.3 `StoneGolem` ortak dünya bossu, overkill'siz katkı defteri, aktif Kral-only XP, tek-oyuncu ödül güvenliği ve `ALLOW_WORLD_BOSSES_IN_PROD = false` kapısı.
  - `Services/StudioTestSuite.luau` — Studio-only izole P2.1..M3, G6 (`RunG6VerifySuite`), G6.4/G7 (`RunG7VerifySuite`) ve G8 (`RunG8VerifySuite`) doğrulama modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera, Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık emirler, `Stable`/`ArcheryRange` 2×2, kamp & `ArcherTower` varyant aktarımı + dinamik menzil önizlemesi, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Responsive `606px` `TopActionBar`, `WorkerPanel`, `BuildPanel` (`ArcheryRange` + kule varyant seçici), `ArmyPanel` (Piyade/Süvari/Okçu varyant seçici), `CampPanel`, `TowerPanel`, `WorldPanel`, veri odaklı `MergePanel`.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü (Military dahil).
  - `CollectionUI.luau` — Bağımsız veri odaklı 6 sekmeli (`Krallar`, `Ana Bina`, `İşçiler`, `Askerler` [Piyade/Süvari/Okçu/Büyücü], `Binalar` [Evler/Oduncu/Madenci/Kuleler], `Ekipman`) RNG & Koleksiyon arayüzü.
  - `SharedWorldUI.luau` — G8 minimum işlevsel Sosyal / Bölge / Düello / Dünya Bossu istemci paneli.

---

## 2. Dondurma Durumu ve Ertelenen Aşamalar (Yeni Plan Onaylanmadı)

- **Aktif Durum:** V0.3 geliştirme donduruldu (`v0.3-mechanics-baseline` @ `24797e1`).
  - G9.4 kodlama aşaması tamamlandı ve kabul edildi.
  - G9.5 ve sonraki V0.3 aşamaları ertelendi.
  - Canlı çalışma zamanı doğrulamaları bekliyor (`docs/TEST_BACKLOG.md` & `docs/QA_COVERAGE_MATRIX.md`).
  - V0.4 tasarım revizyonu kullanıcı tarafından hazırlanıyor.
  - Yeni uygulama planı henüz onaylanmadı — kullanıcı yeni planı onaylayana kadar yeni geliştirme, kaynak kodu değişikliği, denge düzenlemesi veya kapsamlı Studio QA başlatılmayacak.

### Ertelenen V0.3 Backlog Özeti (Korunuyor)
1. **Canlı Roblox Studio Play QA & Regresyon Oturumu (`docs/TEST_BACKLOG.md`, `docs/QA_COVERAGE_MATRIX.md`):** `RunM3VerifySuite`, `RunM3RngDist`, `RunG6VerifySuite`, `RunG7VerifySuite`, `RunG8VerifySuite`, `RunG9VerifySuite`, `RunG94VerifySuite`, önceki regresyonlar (`P2..M2`), 2 istemcili Sosyal/Bölge/Düello/RNG Arena/Dünya Bossu testleri, DataStore çıkış-giriş ve 60 sn performans ölçümleri.
2. **Denge Backlog'u (`docs/BALANCE_BACKLOG.md`):** Shard arbitrajı, RNG Arena `arenaCostOverride` (Cavalry / Legendary / Archer), 4 oyunculu `IronMine` arzı, `BanditHideout` tekrar Shard ve `StoneGolem` HP maddeleri.
3. **UI/UX, Mobil & Görsel Aşama:** Tam UI/mobil uyumluluk, rehberlik (`MECH-040`), nihai modeller, animasyonlar ve VFX.
