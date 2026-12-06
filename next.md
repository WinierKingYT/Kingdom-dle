# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1` (`360.193` bayt derleme OK)  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **P1.1 (`174e614` — Regression Fix) ve P2 (Passive Gold Economy: `Gold`, `PassiveIncomeService`, Ev Lv.1–3 pasif geliri, `Taxation` & `TaxEfficiency`, Schema v5) tamamlandı, canlı Studio Play'de (gerçek 60 sn AFK ölçümü + 20 işçi performans testi dahil) doğrulandı ve GitHub'a push edildi.** W4–W5'e geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 21 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `CURRENCIES`, `STARTING_RESOURCES` (`Wood/Stone/Food/Gold`), `PASSIVE_INCOME`, `REGIONS` (`SharedForest`, `SharedQuarry`), `PROTECTED_ROADS`, `BUILDINGS` (`House` Lv.1–3 + `passiveIncome`, `Barracks`, `LumberCamp`, `MiningCamp`), `WORKER`, `RESOURCE_TYPES`, `OFFLINE` (`ALLOW_DEPLETABLE = false`), `SOLDIER_TYPES`, `ENEMIES.Slime`, `KING_COMBAT`, `RNG` (`KeepVariantBanner`, `EquipmentBanner`, `GetContentDef`), `SKILL_CATEGORIES`, `SKILL_CATEGORY_LABELS`, `SKILLS` (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `Taxation`, `TaxEfficiency`).
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`) ve `isValidWorldPos`.
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, oturum kilidi doğrulamalı (`requireSession`) tüm Remote sözleşmeleri, `120 sn` periyodik kayıt, `BindToClose`, Studio-only `StudioTestHook`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar görseli, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`, köşe kesme önlemeli), `FollowPath`.
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm` tükenmez), `CanPlayerAccess`, atomik `Consume`, `FindReachableActive`, `15 sn` bölge yenileme.
  - `Services/EconomyService.luau` — Sunucu otoriteli `Wood/Stone/Food/Gold` cüzdanı, atomik çoklu para birimi `TrySpend`, negatif/`NaN`/`Inf`/geçersiz tür doğrulaması, `TryGrantRewardOnce`, `LockPlayer`.
  - `Services/SkillService.luau` — Veri odaklı Civilization Skill Tree (`Config.SKILLS` sıralama/kategori/ön koşul/dinamik maliyet, atomik `TryUpgrade`).
  - `Services/ModifierService.luau` — Ortak additive/bounded modifier katmanı (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `BuildingPassiveGoldRate`, `GoldIncomeBonus`, `GoldIncomeMultiplier`, `EffectiveGoldPerMinute`, RNG `productionMult`/`soldierCostMult`).
  - `Services/BuildingService.luau` — Ana köy binaları (Ev Lv.1–3, Kışla) + dış dünya kampları (`LumberCamp`, `MiningCamp`), ayrı köy/açık dünya izinleri, `TryRelocatePendingCamp`, `GetVillageBuildings`, `GetBuildingDetails`.
  - `Services/PassiveIncomeService.luau` — Tek merkezi sunucu pasif altın tick döngüsü (`TICK_INTERVAL = 1.0 sn`), kesirli birikim, oran değişimi öncesi `FlushNow`.
  - `Services/UnitService.luau` — İşçi simülasyonu, kalıcı `assignedResourceType`/`assignedRegionId`/`assignedCampId`, `WaitingForDropoff` yük koruması, teslimat mesafe kontrolü, `RefreshCampDropoff`.
  - `Services/CombatService.luau` — Piyade/Okçu, `EnemyCamp` ve `Slime_1` genel hedefleme, `DamageMob` + `%35` ekipman ganimeti.
  - `Services/KingService.luau` — Özel 2.5D Playable King, O(1) engel kaydırma, ortak dünya `TryGatherNearest`, ortak savaş `TryAttackNearest`, `RefreshStats`.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, `UnlockWithShards`, `EquipItem`.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 5`, katı yükleme durumu (`NewPlayer`/`Loaded`/`LockConflict`/`LoadFailed`/`SessionLost`), atomik `UpdateAsync` + `saveRevision`, Studio izolasyonu (`IdleKingdoms_Studio_V1`), `ALLOW_DEPLETABLE = false` offline kuralı.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera (`WORLD_BOUNDS` uyumlu), Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık bağlamsal emirler, dış dünya kamp ve bekleyen kamp (`RelocateCamp:`) yerleşimi, Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst kaynak/altın/vergi barı, Ev Lv.1–3 yükseltme ve pasif gelir göstergesi, `[İşçiler]`, `[İnşa]`, `[Ordu]`, `[RNG]`, `[Ekipman]`, `[Yetenekler]`, `[Rekabet]`, `[Kral]`, `CampPanel` ve bekleyen kamp uyarısı.
  - `SkillTreeUI.luau` — Bağımsız veri odaklı Civilization Skill Tree kart modülü (kategori, ön koşul, dinamik çoklu kaynak maliyeti).

---

## 2. Onaylanan Sıradaki Aşamalar (Kullanıcı Onayı Bekleniyor)

1. **W4–W5 — Ordu, Kamp Koruması & Savunma Kuleleri.**
2. **W6 — `WorldRunId` & Kalıcı Oyuncu Profili Ayrımı / Merge Altyapısı.**
