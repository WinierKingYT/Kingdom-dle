# Idle Kingdoms — Sistem Bağımlılık ve Yaşam Döngüsü Haritası (`SYSTEM_DEPENDENCY_MAP.md`)

**Son Güncelleme:** 2026-12-08 (G9.4 Collection-Based RNG Arena işlendi: `65` Remote, `0` döngüsel bağımlılık, `SocialService.SetModeAllowedProvider` & `DuelService` `ContentCatalog`/`ModifierService`/`RNGService` entegrasyonu).  
**Kapsam:** `22` sunucu servisi + `Bootstrap.server.luau` + `6` paylaşılan modül + `6` istemci modülü.

---

## 1. `require` Bağımlılık Grafiği (Sıfır Döngüsel Bağımlılık)

Statik DFS taraması (`scratch/g9_static_audit.py`) sonucunda **döngüsel `require` sayısı: `0`** (`REQUIRE_CYCLES: []`). Çift yönlü ihtiyaçlar `Bootstrap.server.luau` üzerinden callback/provider enjeksiyonuyla kırılmıştır.

```mermaid
flowchart TD
    CFG["Shared/Config + Catalogs"] --> ECO["EconomyService"]
    CFG --> NAV["NavigationService"]
    NAV --> PLOT["PlotService"]
    PLOT --> RES["ResourceService"]
    ECO --> SKILL["SkillService"]
    ECO --> RNG["RNGService"]
    PLOT --> RNG
    SKILL --> MOD["ModifierService"]
    RNG --> MOD
    PLOT --> BLD["BuildingService"]
    ECO --> BLD
    RES --> BLD
    MOD --> BLD
    BLD --> PI["PassiveIncomeService"]
    MOD --> PI
    BLD --> PROD["ProductionService"]
    MOD --> PROD
    BLD --> UNIT["UnitService"]
    RES --> UNIT
    MOD --> UNIT
    BLD --> CMB["CombatService"]
    MOD --> CMB
    RES --> CMB
    CMB --> KING["KingService"]
    MOD --> KING
    PROD --> PSS["PlayerStateService"]
    UNIT --> PSS
    CMB --> PSS
    PI --> PSS
    PSS --> WSS["WorldSessionService"]
    KING --> WSS
    WSS --> MRG["MergeService"]
    WSS --> ENC["EncounterService"]
    WSS --> TRD["TradeService"]
    WSS --> TER["TerritoryService"]
    PSS --> SOC["SocialService"]
    PSS --> DUEL["DuelService"]
    CMB --> DUEL
    PSS --> WB["WorldBossService"]
    KING --> WB
```

---

## 2. `Bootstrap.server.luau` Başlangıç Sırası ve Provider / Callback Bağlantıları

| Sıra | İşlem (`Bootstrap.server.luau`) | Açıklama |
|---|---|---|
| 1 | `L31–95`: `ensureRemote` (`65` Remote) | 61 `RemoteFunction` (`DemolishBuilding`, `MoveBuilding`, `DismissWorker`, `DismissSoldier` dahil) + 4 `RemoteEvent`. |
| 2 | `L93–115`: Servis `require` | 22 servis tek sefer yüklenir (`StudioTestSuite` hariç — yalnızca `IsStudio()`). |
| 3 | `L117–120`: Dünya Kurulumu | `PlotService.Init()` → `ResourceService.InitAllPlots()` → `ResourceService.InitSharedRegions()` → `CombatService.Init()`. |
| 4 | `L121–145`: Erişim & Seviye Provider'ları | `BuildingService`, `SkillService`, `RNGService`, `ResourceService` (`Age`/`MergeCount`/`HasContent`/`CivGen`/`CivRunId`); `PlayerStateService.SetServerWorldRunId`; `ModifierService.SetPlayerLevelProvider`; `PlayerStateService.SetOnPlayerLevelChanged → KingService.RefreshStats`; `UnitService.SetCivGenProvider`. |
| 5 | `L146–190`: Oturum & Savaş Kancaları | `isCombatSessionValid` tanımlanır → `CombatService`, `KingService`, `EncounterService`, `ProductionService`, `SocialService`, `TerritoryService`, `DuelService`, `WorldBossService` `SetSessionValidator` bağlanır. `CombatService.SetOnMobKilled` → aktif Kral `15 XP`. |
| 6 | `L191–228`: G8 Koordinasyon Kancaları | `TerritoryService.Init()` → `ModifierService.SetTerritoryBonusProvider` & `SocialService.SetTerritoryCountProvider`; `DuelService` ↔ `EncounterService`/`WorldSessionService`/`SocialService.SetOnInviteAccepted`; `WorldBossService.Init()` → `KingService.SetWorldBossCombatHooks`; `WorldSessionService.AddOnCivilizationChangedListener` (`Social`, `Territory`, `Duel`, `WorldBoss`). |
| 7 | `L454–484`: Merkezi Döngüler (`Start`) | `UnitService`, `CombatService`, `KingService`, `EncounterService`, `PassiveIncomeService`, `ProductionService`, `SocialService`, `TerritoryService`, `DuelService`, `WorldBossService` başlatılır (`ResourceService` kendi `InitSharedRegions` içinde `15 sn` döngü açar). |
| 8 | `L486–683`: Yaşam Döngüsü Bağlantıları | `SetOnSessionLost`, `onPlayerAdded`, `onPlayerRemoving`, `BindToClose`, `120 sn` periyodik autosave döngüsü. |
| 9 | `L685–1358`: Remote Handler & `PlayerAdded` | Tüm Remote işleyicileri bağlanır, ardından `Players.PlayerAdded`/`PlayerRemoving` ve mevcut oyuncular için `onPlayerAdded` tetiklenir. |

**Kullanılmayan / Eksik Callback Denetimi:**
- **Döngüsel bağımlılık:** `0`.
- **Başlatılmayan servis:** `0` (tüm `Init`/`Start` fonksiyonları çağrılıyor).
- **Kullanılmayan callback:** `EncounterService.SetRewardCallbacks` (`EncounterService.luau:L440`) üretim akışında boş (yalnızca test enjeksiyonu için — bilinçli). `SocialService.RegisterTestPlayer` / `StepForTest` vb. yalnızca `IsStudio()` test yardımcılarıdır.
- **G9.2 / G9.3 Eklenen Koordinasyon Kancaları (Sıfır Döngüsel Bağımlılık):**
  1. `CombatService.SetWorldBossCombatHooks` (`WorldBossService.Init` bağlar; `F02`/`F07` kapatıldı).
  2. `SocialService.SetPvPAllowedProvider(DuelService.IsPvPAllowed)` (`F06-A` kapatıldı).
  3. `PlayerStateService.AddOnSaveSucceededListener` (`EncounterService.ReconcilePendingRewards`, `WorldBossService.ReconcilePendingRewards`) + `WorldSessionService.AddActiveActivityChecker` (`F05` kapatıldı).
  4. `WorldSessionService.AddOnCivilizationChangedListener(TradeService.CleanupPlayer)` (`F11` kapatıldı).
  5. `OnSessionLost` & `TransitionUnknown` artık `UnitService`, `CombatService`, `KingService`, `ProductionService`, `PassiveIncomeService`, `EconomyService`, `EncounterService`, `TerritoryService`, `DuelService`, `WorldBossService`, `SocialService`, `TradeService` için yalnızca ilgili oyuncuyu dondurur/temizler (`F08` kapatıldı).
  6. `BuildingService.SetManagementHooks(...)` (`DemolishBuilding` / `MoveBuilding` için döngüsüz servis enjeksiyonu, G9.3-A/B).
  7. `UnitService.SetSessionValidator` / `SetCivRunIdProvider` ve `CombatService.SetCivRunIdProvider` (G9.3-C).
  8. `SocialService.SetModeAllowedProvider(DuelService.IsModeAllowed)` + `DuelService` → `ContentCatalog`/`ModifierService`/`RNGService` (`G9.4` `CollectionArena` doğrulama, bütçe & normalize statlar; `0` döngüsel `require`).

---

## 3. Merkezi Güncelleme Döngüleri Envanteri (`11` Sunucu Döngüsü — `0` Varlık Başına Heartbeat)

| Servis | Döngü Türü | Periyot | Sorumluluk |
|---|---|---|---|
| `UnitService` | `RunService.Heartbeat` | Her kare | İşçi yürüyüşü, toplama, teslimat, `WaitingForDropoff` |
| `CombatService` | `RunService.Heartbeat` | Her kare | Asker, kamp muhafızı, bölge muhafızı, mob, kamp tehdidi (`0.5 sn` iç sayaç), savunma kuleleri |
| `KingService` | `RunService.Heartbeat` | Her kare | Kral hareketi, girdi zaman aşımı (`1.5 sn`), güvenli köy iyileşmesi (`5 HP/sn`) |
| `EncounterService` | `RunService.Heartbeat` | Her kare | Aktif Zindan/Kule arenaları, düşman AI, boss `GroundSlam`/`Enrage50` |
| `DuelService` | `task.spawn` loop | `0.10 sn` | Aktif izole düello birimleri, LoS/AoE, 180 sn süre & sonuç |
| `WorldBossService` | `task.spawn` loop | `0.25 sn` | `StoneGolem` AI, `GolemQuake`, açık dünya asker vuruşları (`F02`), 20 sn reset, 600 sn respawn |
| `ProductionService` | `task.spawn` loop | `0.50 sn` | `IronSmelter` tarif ilerlemesi ve `OutputPending` teslimat denemeleri |
| `TerritoryService` | `task.spawn` loop | `0.50 sn` | 4 karakol fetih ilerlemesi, `Contested`, 30 sn terk edilme |
| `PassiveIncomeService` | `task.spawn` loop | `1.00 sn` | Kesirli pasif Altın birikimi ve cüzdana ekleme |
| `SocialService` | `task.spawn` loop | `2.00 sn` | 30 sn dolmuş veya bayat medeniyet düello davetlerini temizleme |
| `ResourceService` | `task.spawn` loop | `15.0 sn` | Tükenen ortak bölge ve plot doğal kaynaklarının yeniden doğuşu |
| `Bootstrap` | `task.spawn` loop | `120 sn` | Periyodik DataStore autosave (geçiş/Unknown sırasında atlanır) |

---

## 4. Yaşam Döngüsü Matrisi

| Servis | `PlayerAdded` (`InitPlayer`) | `Save/Load` (`Serialize`) | `Freeze` (Merge/NW) | `Merge/NW Reset` | `SessionLost` | `PlayerRemoving` (`Cleanup`) |
|---|---|---|---|---|---|---|
| `PlayerStateService` | `LoadPlayer` → `MarkInitialized` | Kök koordinatör (`v7`) | `CommitCivilizationTransition` | `Sync` / yeni `civId` | `SessionLost` bayrağı | `SavePlayer(true)` / `ReleaseLock` + `Cleanup` |
| `PlotService` | `AssignPlot` | `plotId` | — | `ReleasePlot` → `AssignPlot` | — | `ReleasePlot` |
| `EconomyService` | `InitPlayer` | `GetResources` | `LockPlayer` / `UnlockPlayer` | `Cleanup` → `Init` | `LockPlayer` | `CleanupPlayer` |
| `BuildingService` | `InitPlayer`/`Camps`/`Defenses` | `SerializeBuildings`/`Camps`/`Defenses` | — | `Cleanup` → `Init` | — | `CleanupPlayer` |
| `SkillService` | `InitPlayer` | `Serialize` | — | `Cleanup` → `Init` | — | `CleanupPlayer` |
| `PassiveIncomeService` | `InitPlayer` | `Serialize` | `FlushNow` + `Cleanup` | `Cleanup` → `Init` | `CleanupPlayer` | `CleanupPlayer` |
| `ProductionService` | `InitPlayer` | `Serialize` (inc. `OutputPending`) | `SetPlayerFrozen(true)` | `Cleanup` → `Init` | `CleanupPlayer` | `CleanupPlayer` |
| `UnitService` | `InitPlayer` | `GetWorkersSummary` | `SetPlayerFrozen(true)` | `Cleanup` → `Init` | `SetPlayerFrozen(true)` (`F08` Fixed) | `CleanupPlayer` |
| `CombatService` | `InitPlayer` | `Serialize` | `SetPlayerFrozen(true)` | `Cleanup` → `Init` | `SetPlayerFrozen(true)` (`F08` Fixed) | `CleanupPlayer` |
| `RNGService` | `InitPlayer` (`PersistentProfile`) | `Serialize` | `sessionGuardProvider` engeli | **Korunur (sıfırlanmaz)** | `EconomyService` kilitli | `CleanupPlayer` |
| `KingService` | `InitPlayer` + `RefreshStats` | Ekipman/XP kalıcı | `SetPlayerFrozen(true)` (`F08` Fixed) | `Cleanup` → `Init` | `SetPlayerFrozen(true)` (`F08` Fixed) | `CleanupPlayer` |
| `EncounterService` | — | Kalıcı `firstClears/rewardIds/cd` | Aktif/pending ise geçişi **reddeder** (`F05`) | Aktifse engelli | `CleanupPlayer` | `CleanupPlayer` |
| `TradeService` | — | Yok (anlık işlem) | `IsTransitionInProgress` engeli | `CleanupPlayer` (`F11` Fixed) | `CleanupPlayer` + kilit | `CleanupPlayer` |
| `SocialService` | — | `duelStats` kalıcı | — | `OnPlayerCivilizationChanged` | `CleanupPlayer` | `CleanupPlayer` |
| `TerritoryService` | — | Yok (çalışma zamanı) | — | `OnPlayerCivilizationChanged` | `CleanupPlayer` | `CleanupPlayer` |
| `DuelService` | — | `duelStats` kalıcı | Aktifse geçişi **reddeder** | `OnPlayerCivilizationChanged` | `CleanupPlayer` | `CleanupPlayer` |
| `WorldBossService` | — | Ödül & `rewardId` kalıcı | **Ödül kaydında blokaj yok (`F05`)** | `OnPlayerCivilizationChanged` | `CleanupPlayer` (`F07`) | `CleanupPlayer` (`F07`) |

**`BindToClose` (`Bootstrap.server.luau:L656–671`):** Tüm aktif oyuncular için geçiş/Unknown dışındaysa `SavePlayer(player, true)`, değilse `ReleaseSessionLockOnly(player)` çalıştırır.

---

## 5. Mekanikler Arası Veri Akışı

```text
[İstemci HUD/Input/SharedWorldUI]
   │  RemoteFunction / RemoteEvent (requireSession + sessionValidator)
   ▼
[Bootstrap.server.luau]
   ├─► Ekonomi & Üretim: EconomyService ◄── PassiveIncomeService / UnitService / TradeService / ProductionService
   ├─► Erişim & Bonuslar: PlayerStateService (Age/Merge/Level) + SkillService + RNGService + TerritoryService
   │                      └─► ModifierService (Tek doğrulanmış stat kaynağı; Arena'da Territory hariç)
   ├─► Açık Dünya Savaş: CombatService (Asker/Muhafız/Kule/Mob) + KingService + TerritoryService + WorldBossService
   ├─► İzole Arenalar:   EncounterService (Z=0, Slot 1..4)  ◄── Karşılıklı Dışlama ──► DuelService (Z=200, Slot 1..4)
   └─► Kalıcılık:        PlayerStateService (Tek UpdateAsync snapshot: PersistentProfile + ActiveCivilization)
                          └─► WorldSessionService (NewWorld / Merge atomik geçiş & Unknown doğrulama)
```

---

## 6. Remote Erişim Kontrolleri Özeti (`61` Remote)

- **Sunucu → İstemci (`4` `RemoteEvent`):** `PlotAssigned`, `StateUpdated`, `TowerShot`, `LeaderboardUpdated`.
- **İstemci → Sunucu Salt-Okunur / Başlatma (`3`):** `RequestPlotInfo` (giriş başlatıcı), `RequestState` (`sessionBlocked` bayrağıyla döner), `RequestLeaderboard` (salt-okunur sunucu listesi).
- **İstemci → Sunucu Hareket (`1` `RemoteEvent`):** `KingMoveInput` — `IsSessionActive(player)` kontrol eder; `IsInitialized`/`IsTransitionUnknown` eklenmesi önerilir.
- **İstemci → Sunucu Mutasyon & Sorgu (`53` `RemoteFunction`):** Tamamı `requireSession(player)` (`IsSessionActive` + `IsInitialized` + `not IsTransitionUnknown` + `not IsTransitionInProgress`) korumalıdır:
  - *Köy & Ekonomi (12):* `PlaceBuilding`, `UpgradeBuilding`, `AssignWorker`, `RecruitWorker`, `SimpleWorkerAdjust`, `SimpleAutoBalance`, `AdvanceAge`, `UpgradeSkill`, `ExecuteTrade`, `StartProductionJob`, `PauseProductionJob`, `ResumeProductionJob`.
  - *Kamp & Savunma (8):* `PlaceWorldCamp`, `RelocatePendingCamp`, `PlaceDefenseStructure`, `RelocatePendingDefense`, `CampAdjustWorker`, `CampAdjustGuard`, `AssignGuardsToCamp`, `ToggleCampActive`.
  - *Ordu & Kral (6):* `TrainSoldier`, `AttackCamp`, `IssueUnitCommand`, `KingGather`, `KingAttack`, `KingUseAbility`.
  - *RNG & Koleksiyon (7):* `RollKeepVariant`, `RollTable`, `EquipKeepVariant`, `EquipKing`, `UnlockVariantWithShards`, `RollEquipment`, `EquipItem`.
  - *Dünya & Merge (4):* `RequestWorldSession`, `RequestNewWorld`, `RequestMergeSummary`, `RequestMerge` (tümünde yabancı `targetUserId` reddi mevcut).
  - *Encounter (4):* `StartEncounter`, `AdvanceEncounterStage`, `LeaveEncounter`, `RequestEncounterState`.
  - *G8 Sosyal / Bölge / Düello / Dünya Bossu (12):* `RequestSocialSummary`, `SendDuelInvite` *(not: `F06-A`)*, `RespondDuelInvite`, `RequestTerritories`, `SendSoldiersToTerritory`, `AssignTerritoryGuard`, `RecallTerritoryGuards`, `SelectDuelArmy`, `ForfeitDuel`, `IssueDuelCommand`, `RequestWorldBoss`, `SendSoldiersToWorldBoss`.
