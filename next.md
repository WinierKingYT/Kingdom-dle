# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-07  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **G5 Tamamlandı (`G5.0` `7299b7c`, `G5.1` `6750d4e`, `G5.2` `a7c81f1`, `G5.2.1` `b6dd2b8`, `G5.3` `47151a7`, `G5.4` Commit #3): Birleşik `ContentCatalog`, Transactional RNG Güvenliği, Kral, İşçi, Asker (Piyade/Süvari) ve Bina (Ev/Oduncu/Madenci Kampı) Koleksiyonları, 6 sekmeli `CollectionUI`, Responsive `TopActionBar` ve 205/205 kabul/regresyon testi canlı Studio Play'de doğrulandı.** Merge 2 veya G6/denge geçişine geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 26 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `ContentCatalog.luau` — Birleşik veri odaklı içerik kataloğu (`KeepVariant`, `King`, `WorkerVariant`, `SoldierVariant`, `BuildingVariant`, `Weapon`, `Armor`), 7 nadirlik kademesi (`Common..Secret`), 9 RNG tablosu (`KeepVariantBanner`, `EquipmentBanner`, `KingBanner`, `WorkerBanner`, `InfantryBanner`, `CavalryBanner`, `HouseBanner`, `LumberCampBanner`, `MiningCampBanner`) ve saf `IsContentEligible` / `GetEligibleTableEntries` / `ComputeTableOdds` / `PickWeightedEntry` yardımcıları.
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS`, `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3, `Barracks`, `Stable` 2×2 `MinMerge=1`, `LumberCamp`/`MiningCamp`, `ArcherTower` `MinMerge=2`), `PROTOTYPE_ACCESS` (`ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`), `WORLD_SESSION` (`ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`), `MERGE_TIERS[1]`, `CAMP_GUARD`, `CAMP_THREAT`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE`, `SOLDIER_TYPES` (`Infantry`, `Cavalry`, `Archer`), `ENEMIES`, `KING_COMBAT`, `RNG` (`ContentCatalog` köprüsü), `SKILL_CATEGORIES`, `SKILLS` (`MiningSpeed` dahil).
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
  - `Services/MergeService.luau` — `Merge 0 → 1` gereksinim değerlendirme, zorunlu `expectedSourceCivId` doğrulaması ve atomik Merge koordinasyonu.
  - `Services/StudioTestSuite.luau` — Studio-only izole P2.1, W4, W4.1, W5, W6, M1 ve G5 (`G5-T01..T32`, 16 adımlı senaryo, 10.000 doğal RNG dağılımı, 60 sn 20 işçi performans & 30 sn üretim karşılaştırması) doğrulama modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera, Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık emirler, `Stable` 2×2 / kamp / `ArcherTower` önizleme, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst bar, `[Koleksiyon]` butonu, `WorkerPanel` varyant seçici + satır etiketleri, `BuildPanel`, `ArmyPanel`, `CampPanel`, `TowerPanel`, `WorldPanel`, `MergePanel`.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü.
  - `CollectionUI.luau` — Bağımsız veri odaklı 6 sekmeli (`Krallar`, `Ana Bina`, `İşçiler`, `Askerler`, `Binalar`, `Ekipman`) + alt sekmeli (`Piyade`/`Süvari`, `Evler`/`Oduncu`/`Madenci`) RNG & Koleksiyon arayüzü.

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **Ekonomi & Shard Arbitraj Denge Geçişi / Gerçek 2 İstemci & Mobil QA.**
2. **Merge 2 (`ArcheryRange`, `Archer`, `ArcherTower` tam akışı) & Yayımlanmış Çok Sunuculu Teleport Doğrulaması.**
