# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-07  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **W6.3 (`5833a6a` — Geçiş Güvenliği, `Unknown` Kurtarma, Oyuncu Bazlı Dondurma & Atomik Offline İşareti) ve M1 (First Merge Gameplay Loop: `Merge 0 → 1`, `MergeService`, `Stable`, `Cavalry`, `MiningSpeed`, Birleşik Erişim Kontrolleri, `MergePanel` UI & `M1-T01..T38`) tamamlandı, canlı Studio Play'de doğrulandı ve GitHub'a push edildi.** Sonraki aşamaya geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 24 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS`, `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3, `Barracks`, `Stable` 2×2 `MinMerge=1`, `LumberCamp`/`MiningCamp`, `ArcherTower` `MinMerge=2`), `PROTOTYPE_ACCESS` (`ALLOW_ARCHER_TOWER = false`), `WORLD_SESSION` (`ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`), `MERGE_TIERS[1]`, `CAMP_GUARD`, `CAMP_THREAT`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE`, `SOLDIER_TYPES` (`Infantry`, `Cavalry`, `Archer`), `ENEMIES`, `KING_COMBAT`, `RNG`, `SKILL_CATEGORIES`, `SKILLS` (`MiningSpeed` dahil).
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`).
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, `IsSessionActive` + `IsInitialized` + geçiş/Unknown kilidi korumalı Remote'lar (`RequestMergeSummary`, `RequestMerge` dahil), `120 sn` periyodik kayıt, `BindToClose`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`), `avoidSafePlots`, `FollowPath`, rota sayaçları.
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm`), `IsInsideAnyPlot`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli atomik `Wood/Stone/Food/Gold` cüzdanı, `LockPlayer`/`UnlockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree + `MergeCount` kilit doğrulaması (`MiningSpeed` dahil).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (`MiningSpeed`, `WoodGatherSpeed`, Pasif Gold, Asker/Muhafız/Kule kancaları).
  - `Services/BuildingService.luau` — Ana köy binaları (`House`, `Barracks`, `Stable` 2×2), açık dünya kampları (`GetPlacedCampCount`), savunma kuleleri ve birleşik sunucu `CheckUnlockAccess`.
  - `Services/PassiveIncomeService.luau` — Merkezi sunucu pasif altın döngüsü (`1.0 sn`), kesirli birikim, `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu, oyuncu bazlı dondurma (`SetPlayerFrozen`), `civGeneration` bayat callback koruması, `WaitingForDropoff`.
  - `Services/CombatService.luau` — Veri odaklı `TrainSoldier` & `countsByType` (`Infantry`, `Cavalry`, `Archer`), oyuncu bazlı dondurma, kamp muhafızları, `CampRaider`, merkezi kamp tehdidi & `ArcherTower` döngüsü.
  - `Services/KingService.luau` — 2.5D Playable King hareketi, toplama ve ortak savaş.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, kalıcı koleksiyon/Shard/ekipman.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 7`, `Committed | DefinitiveFailure | Unknown` atomik `CommitCivilizationTransition`, salt-okunur `UpdateAsync` `VerifyAuthoritativeRecord`, atomik offline Food damgası, `civGenerations`, `IdleKingdoms_Studio_V1` izolasyonu.
  - `Services/WorldSessionService.luau` — Mantıksal `WorldRunId` / `CivilizationRunId` koordinasyonu, oyuncu bazlı tam dondurma, `Unknown` & post-commit init kurtarması, ortak `NewWorld` & `ExecuteMergeTransition` hattı.
  - `Services/MergeService.luau` — `Merge 0 → 1` gereksinim değerlendirme, açılım özeti ve atomik Merge koordinasyonu.
  - `Services/StudioTestSuite.luau` — Studio-only izole P2.1, W4, W4.1, W5, W6 ve M1 (`M1-T01..T38` + 20 adımlı senaryo) doğrulama modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera, Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık emirler, `Stable` 2×2 / kamp / `ArcherTower` önizleme, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst bar, `BuildPanel` (`BuildStableButton`, kilitli `ArcherTower`), `ArmyPanel` (`TrainCavalryButton`, `countsByType`), `CampPanel`, `TowerPanel`, `WorldPanel`, `MergeButton` + `MergePanel` + `ConfirmMergeModal`.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü (`MiningSpeed` kilit gösterimi dahil).

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **Ekonomi & Savunma Denge Geçişi / Doğal Oynanış Süre Ölçümü / G5.**
2. **Merge 2 (`ArcheryRange`, `Archer`, `ArcherTower` tam akışı) & Yayımlanmış Çok Sunuculu Teleport Doğrulaması.**
