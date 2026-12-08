# Idle Kingdoms V0.5 — Gerçek Sistem Bağımlılık, Yaşam Döngüsü ve Veri Sahipliği Haritası (`V05_ACTUAL_DEPENDENCY_MAP.md`)

**Tarih:** 2026-12-09 · **Kaynak:** `src/` tam statik taraması (`36` Luau dosyası, `39.632` satır) · **Commit:** `7212bc7` (`v0.3-mechanics-baseline` @ `24797e1`)  
**Not:** Mevcut V0.3 [SYSTEM_DEPENDENCY_MAP.md](SYSTEM_DEPENDENCY_MAP.md) dosyası dokunulmadan korunmuştur; bu belge R1 gerçek kaynak kodu taramasının çıktısıdır ve V0.5 paketi önerisiyle olan farkları gösterir.

---

## 1. Gerçek `require` Bağımlılık Grafiği (`0` Döngüsel Bağımlılık)

Statik DFS taraması (`r1_audit_scan.py`) tüm `36` Luau dosyasında **`0` döngüsel `require`** doğrulamıştır.

```mermaid
flowchart TD
    CAT["ContentCatalog"] --> CFG["Config"]
    CFG --> GM["GridMath"]
    CFG --> UC["UnitCommands"]
    CFG --> ECO["EconomyService"]
    CFG --> NAV["NavigationService"]
    NAV --> PLOT["PlotService"]
    GM --> PLOT
    PLOT --> RES["ResourceService"]
    NAV --> RES
    ECO --> SKILL["SkillService"]
    ECO --> RNG["RNGService"]
    PLOT --> RNG
    CAT --> RNG
    SKILL --> MOD["ModifierService"]
    RNG --> MOD
    PLOT --> BLD["BuildingService"]
    ECO --> BLD
    NAV --> BLD
    RES --> BLD
    MOD --> BLD
    BLD --> PI["PassiveIncomeService"]
    SKILL --> PI
    MOD --> PI
    ECO --> PI
    BLD --> PROD["ProductionService"]
    SKILL --> PROD
    MOD --> PROD
    ECO --> PROD
    RC["RecipeCatalog"] --> PROD
    BLD --> UNIT["UnitService"]
    RES --> UNIT
    MOD --> UNIT
    RNG --> UNIT
    BLD --> CMB["CombatService"]
    RES --> CMB
    MOD --> CMB
    RNG --> CMB
    CMB --> KING["KingService"]
    MOD --> KING
    RES --> KING
    RNG --> KING
    PROD --> PSS["PlayerStateService"]
    PI --> PSS
    SKILL --> PSS
    CMB --> PSS
    UNIT --> PSS
    BLD --> PSS
    ECO --> PSS
    RNG --> PSS
    PSS --> WSS["WorldSessionService"]
    KING --> WSS
    WSS --> MRG["MergeService"]
    WSS --> ENC["EncounterService"]
    ECAT["EncounterCatalog"] --> ENC
    KING --> ENC
    WSS --> TRD["TradeService"]
    WSS --> TER["TerritoryService"]
    CMB --> TER
    PI --> TER
    PSS --> SOC["SocialService"]
    BLD --> SOC
    CMB --> SOC
    UNIT --> SOC
    PSS --> DUEL["DuelService"]
    CMB --> DUEL
    MOD --> DUEL
    RNG --> DUEL
    PSS --> WB["WorldBossService"]
    CMB --> WB
    KING --> WB
    RES --> WB
    ECAT --> WB
```

### İstemci `require` Bağlantıları (`StarterPlayerScripts/`)
- `HUDController.client.luau` (`L11–53`) → `Config`, `ContentCatalog`, `CollectionUI`, `SkillTreeUI`, `SharedWorldUI`.
- `CollectionUI.luau` (`L9–10`) → `Config`, `ContentCatalog`.
- `InputController.client.luau` (`L9–10`) → `Config`, `GridMath`.
- `CameraController.client.luau` (`L10`) → `Config`.
- `SkillTreeUI.luau` & `SharedWorldUI.luau` → bağımlılık enjeksiyonuyla (`HUDController` çağırır).

---

## 2. Çalışma Zamanı Callback / Provider Enjeksiyon Köprüleri (`Bootstrap.server.luau` & Servisler)

`require` döngülerini kıran tüm gerçek çalışma zamanı kancaları (satır numaralarıyla):

| Kaynak (`Bootstrap.server.luau` / Servis) | Bağlanan Kanca | Sağlayıcı / Hedef | V0.5 Etkisi |
|---|---|---|---|
| `Bootstrap:L125,128,133,136,203` | `SetMergeCountProvider` (`Building`, `Skill`, `RNG`, `Resource`, `Production`) | `PlayerStateService.GetMergeCount` | **R4'te ortak `ProgressionResolver`'a bağlanır** |
| `Bootstrap:L126,129,134,135,202` | `SetAgeProvider` (`Building`, `Skill`, `RNG`, `Resource`, `Production`) | `PlayerStateService.GetAge` | **`Retire` (R4)** — Age kaldırılır |
| `Bootstrap:L127` | `BuildingService.SetHasContentProvider` | `RNGService.HasContent` | `Keep` / `Adapt` (stage bilgisi R8) |
| `Bootstrap:L130–132` | `SkillService.SetOnSkillUpgraded` | `CombatService.RefreshSoldierStats` | `Adapt` (R9 tek Modifier pipeline) |
| `Bootstrap:L137–141,148,177–185,196–199,204–207` | `SetCivGenProvider` / `SetCivRunIdProvider` / `SetCivContextProvider` (`RNG`, `Unit`, `Combat`, `King`, `Production`) | `PlayerStateService.GetCivGeneration` / `GetActiveCivilizationMeta` | **`Adapt` (R3/R4)** — `kingdomId` + `npcGeneration` / `worldSessionGen` ayrılır |
| `Bootstrap:L142` | `PlayerStateService.SetServerWorldRunId` | `WorldSessionService.GetServerWorldRunId()` | `Keep` / `Adapt` (R10/R11) |
| `Bootstrap:L143–147` | `ModifierService.SetPlayerLevelProvider` & `PlayerStateService.SetOnPlayerLevelChanged` | `GetPlayerLevel` / `KingService.RefreshStats` | `Keep` / `Adapt` (R14) |
| `Bootstrap:L176,181,195,200,201,211,214,218,226` | `SetSessionValidator` (`9` servis) | `isCombatSessionValid` (`Bootstrap:L149–175`) | `Keep` — R2'de `RemoteRouter`/`SessionGuard` modülüne taşınır |
| `Bootstrap:L186–194` | `CombatService.SetOnMobKilled` | `PlayerStateService.AddPlayerXP` (yalnız `King`) | `Adapt` (R14: Kral + ordu aktif katkı XP) |
| `Bootstrap:L208–209,222,234` | `WorldSessionService.SetActiveEncounterChecker` & `AddActiveActivityChecker` | `EncounterService`, `DuelService`, `WorldBossService` | `Adapt` (R4/R13: aktif Raid + Fetih engeli eklenir) |
| `Bootstrap:L210,235` | `PlayerStateService.AddOnSaveSucceededListener` | `EncounterService.ReconcilePendingRewards`, `WorldBossService.ReconcilePendingRewards` | **`Replace` (R3)** — dayanıklı ödül defterine yükselir (`F05`) |
| `Bootstrap:L212,217,223,232,233` | `WorldSessionService.AddOnCivilizationChangedListener` | `Social`, `Territory`, `Duel`, `WorldBoss`, `Trade` | **`Adapt` (R4/R11)** — Merge'de `TerritoryService` sahipliği **artık düşürülmez** (`R01-05`) |
| `Bootstrap:L215–216` | `ModifierService.SetTerritoryBonusProvider`, `SocialService.SetTerritoryCountProvider` | `TerritoryService` | `Adapt` (R9/R11) |
| `Bootstrap:L220,227,518` | `SetShotVisualCallback` (`Combat`, `Duel`, `WorldBoss`) | `towerShotEvent:FireAllClients` | `Keep` |
| `Bootstrap:L221,219` | `EncounterService.SetExtraActivityBlocker`, `DuelService.SetActiveEncounterChecker` | Karşılıklı dışlama (`Encounter ↔ Duel`) | `Keep` |
| `Bootstrap:L224,532–533` | `SocialService.SetOnInviteAccepted`, `SetPvPAllowedProvider`, `SetModeAllowedProvider` | `DuelService` (`G9.2`, `G9.4`) | `Keep` |
| `Bootstrap:L228–231` + `WorldBossService:L350` | `KingService.SetWorldBossCombatHooks` & `CombatService.SetWorldBossCombatHooks` | `WorldBossService` (`F02` birleşik hat) | `Adapt` (R2 `AttackResolver` + R15) |
| `Bootstrap:L278–296` | `BuildingService.SetManagementHooks` | `Unit`, `Combat`, `Production`, `PassiveIncome`, `PlayerState` (`G9.3`) | `Adapt` (R6/R7 iş kuyruğu & kapasite) |
| `Bootstrap:L298–309` | `RNGService.SetSessionGuardProvider` | `TransitionUnknown` / `TransitionInProgress` / `Economy.IsLocked` | `Keep` |
| `EncounterService:L1518` | `KingService.SetEncounterCombatHooks` | `EncounterService` | `Adapt` (R16 10 katlı Dungeon) |

---

## 3. Gerçek Döngü & Tick Envanteri (`12` Sunucu Döngüsü — `0` Varlık Başına Heartbeat)

| # | Dosya & Satır | Tür | Periyot | Sorumluluk | R2 / V0.5 Notu |
|---:|---|---|---|---|---|
| 1 | `UnitService.luau:L670` | `RunService.Heartbeat` | Her kare | İşçi hareket, toplama, teslimat, `WaitingForDropoff` | R7/R10: 8 oyuncu NPC bütçesi & chunk gen |
| 2 | `CombatService.luau:L1934` | `RunService.Heartbeat` | Her kare | `stepCombat` (`L1062–2011`: asker, muhafız, mob, raider, tehdit `0.5s`, kule) | **R2.1:** alt modüllere delege eden tek `Heartbeat` korunur |
| 3 | `KingService.luau:L361` | `RunService.Heartbeat` | Her kare | Kral hareketi, 1.5s girdi timeout, güvenli köy iyileşmesi | R14: yakındaki birimlere aura taraması (throttled) |
| 4 | `EncounterService.luau:L1528` | `RunService.Heartbeat` | Her kare | İzole arena AI, boss `GroundSlam`/`Enrage50` | R16: 10 katlı Dungeon & geçici ordu kopyaları |
| 5 | `DuelService.luau:L1345` | `task.spawn` | `0.10 sn` | İzole `ArmyDuel`/`CollectionArena` birimleri & 180 sn timer | R2/R19: ortak `AttackResolver` paylaşımı |
| 6 | `WorldBossService.luau:L1127` | `task.spawn` | `0.25 sn` | `StoneGolem` AI, `GolemQuake`, reset/respawn | R15: 10 dk RNG/garanti & ölçekleme |
| 7 | `ProductionService.luau:L620` | `task.spawn` | `0.50 sn` | `IronSmelter` ilerleme & `OutputPending` | R6/R17: inşaat kuyruğu / özel üretim binaları kalıbı |
| 8 | `TerritoryService.luau:L758` | `task.spawn` | `0.50 sn` | 4 karakol fetih & 30 sn terk edilme | R11: dinamik bölge & haydut karşı saldırısı |
| 9 | `PassiveIncomeService.luau:L148` | `task.spawn` | `1.00 sn` | Kesirli pasif Altın | R5: Altın depo cap bağlantısı |
| 10 | `SocialService.luau:L609` | `task.spawn` | `2.00 sn` | Bayat 30 sn davet temizliği | `Keep` |
| 11 | `ResourceService.luau:L365` | `task.spawn` | `15.0 sn` | Doğal kaynak respawn | R10: 10 dk / `%20` chunk yenilenmesiyle entegre |
| 12 | `Bootstrap.server.luau:L750` | `task.spawn` | `120 sn` | Periyodik autosave (`TransitionInProgress`/`Unknown` atlanır) | R3: DataStore bütçe & tek mutasyon koordinatörü |

*(Ek: `Bootstrap.server.luau:L2286` ve `StudioTestSuite.luau:L659,1235,1388,3187,4121,5294` yalnız Studio benchmark'larında geçici olarak bağlanıp kesilen ölçüm `Heartbeat`'leridir.)*

---

## 4. Gerçek Remote Sözleşmesi ve Doğrulama Durumu (`65` Remote)

`Bootstrap.server.luau:L31–95` üzerinde tanımlı **61 `RemoteFunction` + 4 `RemoteEvent`**:
- **Sunucu → İstemci (`4` `RemoteEvent`):** `PlotAssigned` (`L31`), `StateUpdated` (`L32`), `TowerShot` (`L80`), `LeaderboardUpdated` (`L87`).
- **İstemci → Sunucu Salt-Okunur / Başlatma (`3`):** `RequestPlotInfo` (`L830`, `IsSessionActive`), `RequestState` (`L847`, `sessionBlocked` döndürür), `RequestLeaderboard` (`L1006`, salt-okunur).
- **İstemci → Sunucu Hareket (`1` `RemoteEvent`):** `KingMoveInput` (`L1145` — G9.2-D sonrası `requireSession + rateLimit + finiteNum` korumalı).
- **İstemci → Sunucu Mutasyon & Sorgu (`57` `RemoteFunction`):** Tamamı (`57/57`) `requireSession(player)` korumalıdır.
  - `targetUserId` doğrulamalı (`5`): `RequestWorldSession`, `RequestNewWorld`, `RequestMergeSummary`, `RequestMerge`, `SendDuelInvite`.
  - `checkRemoteRateLimit` korumalı (`9`): `DismissWorker`, `DismissSoldier`, `DemolishBuilding`, `MoveBuilding`, `RollTable`, `EquipKing`, `EquipItem`, `KingMoveInput`, `ExecuteTrade`.
  - `isFiniteNumber` / `isFiniteVector3` korumalı (`8`): `PlaceBuilding`, `MoveBuilding`, `KingMoveInput`, `KingUseAbility`, `PlaceWorldCamp`, `RelocatePendingCamp`, `PlaceDefenseStructure`, `RelocatePendingDefense`.
  - `safeVillage + combatCtxGuard` korumalı (`2`): `EquipKing`, `EquipItem`.
  - **R2 Gözlemi:** `RollKeepVariant`, `UnlockVariantWithShards`, `RollEquipment`, `PlaceBuilding`, `TrainSoldier` gibi uçlarda rate-limit yoktur (sunucu maliyet/dedup koruması vardır); R2'de `RemoteRouter` çıkarılırken ortak rate-limit politikası standartlaştırılabilir.

---

## 5. Gerçek Yaşam Döngüsü ve Veri Sahipliği (V0.3 Gerçek vs V0.5 Hedef)

### 5.1 Yaşam Döngüsü Sırası (`Bootstrap.server.luau:L553–758`)
1. **`onPlayerAdded` (`L603–706`):** `PlayerStateService.LoadPlayer` (UpdateAsync lock + v1–v7 migrate + atomik offline Food damgası) → `PlotService.AssignPlot` (boş plot yoksa `ReleaseSessionLockOnly`, kayda yazmaz) → `pcall` içinde 11 servis `InitPlayer` → hata olursa `ReleaseSessionLockOnly + cleanupAllPlayerServices` → `MarkInitialized` → `PlotAssigned` + `pushState`.
2. **`OnSessionLost` (`L553–579`):** G9.2-C (`F08`) ile tek-oyuncu tam dondurma: `Encounter/Duel/WorldBoss/Territory/Social/Trade/Production/PassiveIncome` cleanup + `Production/Unit/Combat/King` `SetPlayerFrozen(true)` + `Economy.LockPlayer` + prod'da 2 sn sonra kick.
3. **`onPlayerRemoving` (`L710–729`) & `BindToClose` (`L731–746`):** `TransitionInProgress` veya `TransitionUnknown` ise yalnız `ReleaseSessionLockOnly`; değilse `SavePlayer(player, true)` → `cleanupAllPlayerServices` (`L581–601`, 18 servis ters sırada temizlenir + `remoteRateLimits[uid] = nil`).

### 5.2 Veri Sahipliği Karşılaştırması ve Döngüsel Bağımlılık Riskleri
| Veri Alanı | V0.3 Gerçek Sahip (Dosya) | V0.5 Hedef Sahip & Faz | Döngü Riski & Kırılma Yöntemi |
|---|---|---|---|
| Kalıcı Profil & Oturum | `PlayerStateService` (`Schema v7`) | `PlayerStateService` (`Schema v8`: `profile + kingdom + operations`, **R3**) | `PlayerStateService` şu an 9 servisi `require` ediyor (`L10–18`). R3'te yeni servisleri doğrudan `require` etmek yerine serializer/hook kayıt portları kullanılmalı. |
| Depo Kapasitesi vs Cüzdan | Yok (`EconomyService` sınırsız) | `EconomyService` (cüzdan) + `CapacityProvider` port (**R5**) | `BuildingService` ↔ `EconomyService` döngüsünü önlemek için `EconomyService.SetCapacityProvider(...)` kullanılmalı (`BuildingService` zaten `EconomyService`'i `require` ediyor). |
| Erişim & Limitler (`Age`/`Merge`/`Keep`) | 6 servise dağılmış `SetAgeProvider` + `SetMergeCountProvider` + `BuildingService.CheckUnlockAccess` | Tek saf veri/kural modülü `Shared/ProgressionResolver.luau` (**R4**) | Saf fonksiyon modülü (`Config` + read-only snapshot) → `0` servis `require` bağımlılığı. |
| İnşaat & Eğitim Kuyruğu | Yok (`UnitService.RecruitWorker` `task.delay`; `CombatService.TrainSoldier` anlık) | `BuildingService` (`constructionJobs`) + `UnitService`/`CombatService` (`trainingJobs`) + paylaşılan `Shared/JobMath` (**R6–R7**) | Kuyruk durumları `kingdom` şemasında R3'ten itibaren ayrılır. |
| Dış Dünya Sahipliği | `BuildingService` (kamplar/kuleler `ActiveCiv` içinde!) + `TerritoryService` (RAM) | Sunucu-özel `WorldSession` + `TerritoryService` + 5 dk rejoin rezervi (**R11**) | **KRİTİK V0.3 FARKI:** V0.3'te `camps` ve `defenses` DataStore'a kaydediliyor (`PlayerStateService:L1347–1348`); V0.5'te (`R01-09`) dış yapılar başka sunucuya taşınmaz, yalnız aynı sunucuda Merge + 5 dk rejoin boyunca korunur. |
| Savaş Hasar & LoS & AoE | `CombatService`, `DuelService`, `EncounterService`, `WorldBossService` (4 ayrı yol) | `Services/Combat/AttackResolver.luau` (**R2.1**, R12/R15/R16/R19) | Alt modül yalnız `Config` + `Workspace` Raycast kullanır → 4 servis döngüsüz tüketir. |
| Bonus & Stat Pipeline | `ModifierService` (`RNG` + `Skill` `require`, `Level` + `Territory` provider) | `ModifierService` + `CombatContext` allowlist + `BuffProvider` (**R9**) | Buff/Irk/Anıt/Set için `Set*Provider` veya read-only snapshot; yeni `require` kenarı eklenmez. |
