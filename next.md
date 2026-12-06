# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **W6 — Persistent Profile & World Sessions (`W6.0: 0a7e90e`, `W6.1: d718e79`, `W6.2`: Schema v7 `PersistentProfile` + `ActiveCivilization`, `WorldSessionService`, güvenli `RequestNewWorld` geçişi, `WorldPanel` UI, `W6-T01..T26` + 10 hata enjeksiyonu & P2/W4/W5 regresyonları) tamamlandı, canlı Studio Play'de doğrulandı ve GitHub'a push edildi.** M1'e geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 23 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS`, `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3, `Barracks`, `LumberCamp`/`MiningCamp`, `ArcherTower` `MinMerge=2`), `PROTOTYPE_ACCESS`, `WORLD_SESSION` (`ALLOW_NEW_WORLD_IN_PROD = false`), `CAMP_GUARD`, `CAMP_THREAT`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE` (`ALLOW_DEPLETABLE = false`), `SOLDIER_TYPES`, `ENEMIES` (`Slime`, `ForestSlime`, `QuarrySlime`, `CampRaiderForest`, `CampRaiderQuarry`), `KING_COMBAT`, `RNG`, `SKILL_CATEGORIES`, `SKILLS`.
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`).
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, `IsSessionActive` + `IsInitialized` + geçiş kilidi korumalı Remote'lar (`RequestWorldSession`, `RequestNewWorld` dahil), `NoFreePlot` / init hatası güvenli kilit bırakma, `120 sn` periyodik kayıt, `BindToClose`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`), `avoidSafePlots`, `FollowPath`, rota ölçüm sayaçları.
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm`), `IsInsideAnyPlot`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli atomik `Wood/Stone/Food/Gold` cüzdanı, doğrulama, `TryGrantRewardOnce`, `LockPlayer`/`UnlockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree (`Config.SKILLS`).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (Üretim, Pasif Gold, Asker/Muhafız, Kule istatistikleri).
  - `Services/BuildingService.luau` — Ana köy binaları, genelleştirilmiş `sizeX×sizeZ` açık dünya kampları ve ayrı `DefenseStructure` kayıtları (`ArcherTower`, `SetMergeCountProvider` + `CheckUnlockAccess`).
  - `Services/PassiveIncomeService.luau` — Tek merkezi sunucu pasif altın tick döngüsü (`TICK_INTERVAL = 1.0 sn`), kesirli birikim, `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu, kamp otomasyonu, tehdit altında güvenli `WaitingForDropoff` duraklatma & otomatik devam.
  - `Services/CombatService.luau` — Piyade/Okçu, kamp muhafızları, `CampRaider`, merkezi `0.5 sn` kamp tehdit değerlendiricisi, merkezi `ArcherTower` PvE-only savaş döngüsü.
  - `Services/KingService.luau` — 2.5D Playable King hareketi, toplama ve ortak savaş.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, `UnlockWithShards`, `EquipItem` (kalıcı profil verisi).
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 7` (`persistentProfile` + `activeCivilization`), güvenli ileri-sürüm korumalı migration (`v1–v6 → v7`), `CommitCivilizationTransition`, `QueryPersistedTransitionId`, `ReleaseSessionLockOnly`, Studio test çıkış kilit bırakma & hata enjeksiyon kancası, `IdleKingdoms_Studio_V1` izolasyonu.
  - `Services/WorldSessionService.luau` — Mantıksal `WorldRunId` / `CivilizationRunId` koordinasyonu, test edilebilir adapter (`StudioLocalAdapter` / `ReservedServerIdAdapter`), 11 adımlı güvenli `RequestNewWorld` geçişi ve M1 Merge hazırlığı.
  - `Services/StudioTestSuite.luau` — Yalnızca `RunService:IsStudio()` altında yüklenen izole P2.1, W4, W4.1, W5 ve W6 (`W6-T01..T26` + 10 hata enjeksiyonu) doğrulama modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera (`WORLD_BOUNDS` uyumlu), Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık bağlamsal emirler, kamp & `ArcherTower` hayalet + `24 stud` menzil önizlemesi, kule tıklama seçimi, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst bar, `BuildPanel`, `CampPanel` (tehdit/kule/duraklama), `TowerPanel`, kozmetik `TowerShot`, `WorldButton` + `WorldPanel` + `ConfirmNewWorldModal` ve tüm yönetim panelleri.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü.

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **M1 — İlk Merge / Prestige Döngüsü & Kule/Yetenek Kalıcı Kilit Entegrasyonu.**
2. **Yayımlanmış Test Deneyiminde Gerçek `TeleportOptions.ReservedServerId` Doğrulaması & W5/W6 Denge Geçişi.**
