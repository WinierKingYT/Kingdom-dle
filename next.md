# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **W4.1 (`6c87606` — Savaş/Navigasyon/Footprint İyileştirmeleri) ve W5 (World Threats & Defense Structures: `CampRaider`, Kamp Tehdit Durum Makinesi, `ArcherTower` Savunma Yapıları, Schema v6 & `CampPanel`/`TowerPanel` UI) tamamlandı, canlı Studio Play'de doğrulandı ve GitHub'a push edildi.** W6'ya geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 22 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS` (`SharedForest`, `SharedQuarry` + `ArcherTower` izni), `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3, `Barracks`, `LumberCamp`/`MiningCamp`, `ArcherTower` `1×1` `80W+60S` `MinMerge=2`), `PROTOTYPE_ACCESS`, `CAMP_GUARD`, `CAMP_THREAT`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE` (`ALLOW_DEPLETABLE = false`), `SOLDIER_TYPES`, `ENEMIES` (`Slime`, `ForestSlime`, `QuarrySlime`, `CampRaiderForest`, `CampRaiderQuarry`), `KING_COMBAT`, `RNG`, `SKILL_CATEGORIES`, `SKILLS`.
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`).
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, `IsSessionActive` + `IsInitialized` korumalı Remote'lar (`PlaceDefenseStructure`, `RelocatePendingDefense`, `TowerShot` dahil), `NoFreePlot` / init hatası güvenli kilit bırakma, `120 sn` periyodik kayıt, `BindToClose`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`), `avoidSafePlots` mob güvenli alan kaçınması, `FollowPath`, rota ölçüm sayaçları (`GetMetrics`).
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm`), `IsInsideAnyPlot`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli atomik `Wood/Stone/Food/Gold` cüzdanı, doğrulama, `TryGrantRewardOnce`, `LockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree (`Config.SKILLS` sıralama/kategori/ön koşul/maliyet).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (Üretim, Pasif Gold, Asker/Muhafız + W5 `TowerDamage`/`TowerRange`/`TowerAttackInterval`/`TowerCapacity`).
  - `Services/BuildingService.luau` — Ana köy binaları, genelleştirilmiş `sizeX×sizeZ` açık dünya kampları (sıfır kaymalı `anchorNx`/`anchorNz`, `threatState`) ve ayrı `DefenseStructure` kayıtları (`ArcherTower`, `CheckUnlockAccess`, `TryPlaceDefenseStructure`, `TryRelocatePendingDefense`).
  - `Services/PassiveIncomeService.luau` — Tek merkezi sunucu pasif altın tick döngüsü (`TICK_INTERVAL = 1.0 sn`), kesirli birikim, `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu, kamp otomasyonu, tehdit altında güvenli `WaitingForDropoff` duraklatma & otomatik devam, CPU ölçümü (`GetPerfMetrics`).
  - `Services/CombatService.luau` — Piyade/Okçu, kamp muhafızları, `CampRaider` kamp tehdit AI, merkezi `0.5 sn` kamp tehdit değerlendiricisi (`Safe/Threatened/UnderAttack/Recovering`), merkezi `ArcherTower` PvE-only savaş döngüsü, kontrollü geri çekilme & sticky hedef taraması, CPU/tarama ölçümü (`GetPerfMetrics`).
  - `Services/KingService.luau` — 2.5D Playable King hareketi, toplama ve ortak savaş.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, `UnlockWithShards`, `EquipItem`.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 6` (`defenses` + eski kayıt migration), `playerInitialized` koruması, `ReleaseSessionLockOnly`, Studio test çıkış kilit bırakma, atomik `UpdateAsync` + `saveRevision`, Studio izolasyonu (`IdleKingdoms_Studio_V1`).
  - `Services/StudioTestSuite.luau` — Yalnızca `RunService:IsStudio()` altında yüklenen izole P2.1, W4, W4.1 ve W5 kabul/senaryo/performans test modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera (`WORLD_BOUNDS` uyumlu), Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık bağlamsal emirler, kamp & `ArcherTower` hayalet + `24 stud` menzil önizlemesi, kule tıklama seçimi (`World.Defenses`), Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst kaynak/altın/vergi barı, `BuildPanel` (`ArcherTower` dahil), `CampPanel` (işçi + muhafız + gerçek tehdit durumu + yakın kule sayısı + duraklama nedeni), `TowerPanel` (istatistik & menzil), kozmetik `TowerShot` ok ışını, tüm yönetim panelleri.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü.

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **W6 — `WorldRunId` & Kalıcı Oyuncu Profili Ayrımı / Merge Altyapısı.**
2. **M1 — İlk Merge / Prestige Döngüsü & Kule/Yetenek Kilit Entegrasyonu.**
