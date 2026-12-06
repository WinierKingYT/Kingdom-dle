# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **P2.1 (`ba3a385` — Plot/Kayıt Güvenliği & `StudioTestSuite`) ve W4 (Military Automation & Camp Guards: Kamp Muhafızlığı, Çok Hedefli Moblar, `CampPanel` Savunma Arayüzü & 60 sn Karma Performans Ölçümü) tamamlandı, canlı Studio Play'de doğrulandı ve GitHub'a push edildi.** W5'e geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 22 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES`, `PASSIVE_INCOME`, `REGIONS` (`SharedForest`, `SharedQuarry`), `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3 + `passiveIncome`, `Barracks`, `LumberCamp`/`MiningCamp` `guardCapacity = 5`), `CAMP_GUARD`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE` (`ALLOW_DEPLETABLE = false`), `SOLDIER_TYPES`, `ENEMIES` (`Slime`, `ForestSlime`, `QuarrySlime`), `KING_COMBAT`, `RNG`, `SKILL_CATEGORIES`, `SKILLS`.
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`).
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, `IsSessionActive` + `IsInitialized` korumalı Remote'lar (`CampAdjustGuard`, `AssignGuardsToCamp` dahil), `NoFreePlot` / init hatası güvenli kilit bırakma, `120 sn` periyodik kayıt, `BindToClose`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`), `FollowPath`, rota ölçüm sayaçları (`GetMetrics`).
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm`), `IsInsideAnyPlot`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli atomik `Wood/Stone/Food/Gold` cüzdanı, doğrulama, `TryGrantRewardOnce`, `LockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree (`Config.SKILLS` sıralama/kategori/ön koşul/maliyet).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (Üretim, Pasif Gold + W4 Asker/Muhafız/Kule istatistik kancaları).
  - `Services/BuildingService.luau` — Ana köy binaları (Ev Lv.1–3, Kışla) + açık dünya kampları (`LumberCamp`, `MiningCamp`), `TryRelocatePendingCamp`, `GetVillageBuildings`, `GetBuildingDetails`.
  - `Services/PassiveIncomeService.luau` — Tek merkezi sunucu pasif altın tick döngüsü (`TICK_INTERVAL = 1.0 sn`), kesirli birikim, `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu, kamp otomasyonu, `WaitingForDropoff` yük koruması, CPU ölçümü (`GetPerfMetrics`).
  - `Services/CombatService.luau` — Piyade/Okçu, W4 kamp muhafız otomasyonu (`MovingToGuard`/`Guarding`/`GuardChasing`/`Fighting`/`GuardReturning`), çok hedefli moblar (Kral + asker + muhafız, köy güvenli alan koruması, engel-farkındalıklı dönüş), `AttackCamp` muhafız koruması, Schema v5 uyumlu muhafız kaydı, CPU ölçümü (`GetPerfMetrics`).
  - `Services/KingService.luau` — 2.5D Playable King hareketi, toplama ve ortak savaş.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, `UnlockWithShards`, `EquipItem`.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 5`, `playerInitialized` koruması, `ReleaseSessionLockOnly`, atomik `UpdateAsync` + `saveRevision`, Studio izolasyonu (`IdleKingdoms_Studio_V1`).
  - `Services/StudioTestSuite.luau` — Yalnızca `RunService:IsStudio()` altında yüklenen izole P2.1 & W4 doğrulama ve 60 sn performans test modülü.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera (`WORLD_BOUNDS` uyumlu), Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık bağlamsal emirler (kendi kampına seçili askerleri muhafız atama dahil), kamp & bekleyen kamp yerleşimi, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst kaynak/altın/vergi barı, Ev Lv.1–3 yükseltme, genişletilmiş `CampPanel` (işçi + muhafız sayısı/kapasitesi, `SAVUNMASIZ`/oto savunma durumu, `+1/-1 Muhafız`), tüm yönetim panelleri.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü.

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **W5 — Savunma Kuleleri & Dış Dünya Saldırı Mekanikleri.**
2. **W6 — `WorldRunId` & Kalıcı Oyuncu Profili Ayrımı / Merge Altyapısı.**
