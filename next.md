# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-07  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **M2 Tamamlandı (`M2.0` `a373e6e`, `M2.1` `a41e980`, `M2.2` Commit #3): Çok seviyeli `Merge 0 → 1 → 2` (Merge 3 kapalı), `ArcheryRange` (`2×2`, `+4` ordu), menzilli Okçu savaşı & sınırlı Raycast görüş hattı, doğal Merge 2 `ArcherTower` erişimi, `ArcherBanner` & `ArcherTowerBanner` varyant koleksiyonları, Military Skill Tree (`ArcheryDamage`, `TowerEngineering`), veri odaklı `MergePanel` ve `236/236` kabul/regresyon testi canlı Studio Play'de doğrulandı.** M3 veya G6'ya geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 26 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `ContentCatalog.luau` — Birleşik veri odaklı içerik kataloğu (`KeepVariant`, `King`, `WorkerVariant`, `SoldierVariant` [Piyade/Süvari/Okçu], `BuildingVariant` [Ev/Kamp/Okçu Kulesi], `Weapon`, `Armor`), 7 nadirlik kademesi (`Common..Secret`), 11 RNG tablosu (`ArcherBanner` & `ArcherTowerBanner` dahil), veri odaklı `GetDefaultSoldierVariant`/`GetDefaultBuildingVariant` ve saf `IsContentEligible` / `GetEligibleTableEntries` / `ComputeTableOdds` / `PickWeightedEntry` yardımcıları.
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
  - `Services/MergeService.luau` — Veri odaklı çok seviyeli Merge (`0 → 1 → 2`, `Merge 3` kapalı) gereksinim değerlendirme, zorunlu `expectedSourceCivId` doğrulaması ve atomik Merge koordinasyonu.
  - `Services/StudioTestSuite.luau` — Studio-only izole P2.1..M1, G5 (`G5-T01..T32`, `G5.3`, `G5.4`) ve M2 (`RunM2VerifySuite`, `RunM2RngDist`, `RunM2BalanceCompare`, `RunM2Perf60s`) doğrulama modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera, Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık emirler, `Stable`/`ArcheryRange` 2×2, kamp & `ArcherTower` varyant aktarımı + dinamik menzil önizlemesi, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Responsive `606px` `TopActionBar`, `WorkerPanel`, `BuildPanel` (`ArcheryRange` + kule varyant seçici), `ArmyPanel` (Piyade/Süvari/Okçu varyant seçici), `CampPanel`, `TowerPanel`, `WorldPanel`, veri odaklı `MergePanel`.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü (Military dahil).
  - `CollectionUI.luau` — Bağımsız veri odaklı 6 sekmeli (`Krallar`, `Ana Bina`, `İşçiler`, `Askerler` [Piyade/Süvari/Okçu], `Binalar` [Evler/Oduncu/Madenci/Okçu Kulesi], `Ekipman`) RNG & Koleksiyon arayüzü.

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **Denge Revizyonu (Bölüm 23 açık notları: Shard arbitrajı, Merge erişim süresi, savunmasız kamp kesintisi, RNG maliyet/fayda) & Gerçek 2 İstemci / Mobil QA.**
2. **Yayımlanmış Çok Sunuculu Teleport Doğrulaması / M3 veya G6** *(kendiliğinden başlatılmayacak, kullanıcı onayı bekleniyor)*.
