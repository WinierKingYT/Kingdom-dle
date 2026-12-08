# Idle Kingdoms — Test ve QA Kapsam Matrisi (`QA_COVERAGE_MATRIX.md`)

**Son Güncelleme:** 2026-12-08 (G9.2 & G9.3 kodlama tamamlandı; `StudioTestSuite.luau` artık `32` eylem ve `RunG9VerifySuite` içeriyor).  
**Kural:** Offline Python kontrolleri ve `rojo build` **canlı Luau çalışma zamanı doğrulaması değildir**; aşağıda kesin olarak ayrılmıştır.

---

## 1. Mekanik Bazlı Test Kapsam Matrisi

| MechanicId | Mekanik | Kabul Testi (`StudioTestSuite`) | Regresyon Testi | Son Çalıştırılan | Çalıştırılmamış / Ertelenen | Gerekli Ortam & Ön Koşul | Eksik Test Kapsamı |
|---|---|---|---|---|---|---|---|
| `MECH-001` | Profil & Oturum Kilidi | `RunP21VerifyPlotAndSaveSafety`, `RunW6VerifySuite` (`F01..F10`) | `RunM1VerifySuite`, `RunG5VerifySuite` | M2 oturumu (**PASS**) | G6/G7/G8 yeni profil alanları (`playerXP`, `duelStats`) canlı reload | Studio Play + API Services (`IdleKingdoms_Studio_V1`) | `F08` (`OnSessionLost` worker freeze), `F09` (`recentRewardIds` 32 taşma) testi yok |
| `MECH-002` | 4 Plot, Grid & Kamera | `T01`, `T02`, `RunP21VerifyPlotAndSaveSafety` | Tüm paketler | M2 oturumu (**PASS**) | Gerçek 2–4 istemcili Test Server, mobil dokunmatik | Studio Test Server (`2–4 Players`) + Device Emulator | Çok istemcili eş zamanlı plot/kamera testi |
| `MECH-003` | Ana Köy İnşaatı | `T05`, `T06`, `RunM1/G54/M2/M3/G7VerifySuite` | `RunG54VerifySuite` | M2 (**PASS**); M3/G7 **Çalıştırılmadı** | `MageAcademy`, `Market`, `IronSmelter` canlı Studio | Studio Play | `IronSmelter`/`Market` canlı yerleştirme & 2×2 engel testi |
| `MECH-004` | Ev Yükseltme (`Lv.1–3`) | `RunP2VerifySuite` (`P2-T07/T14`), `RunG54VerifySuite` | `RunM2VerifySuite` | M2 oturumu (**PASS**) | Fare tıklamasıyla görsel çatı QA | Studio Play | Diğer binalarda yükseltme yok |
| `MECH-005` | `pendingPlacement` Taşıma | `RunW4/W5/G54VerifySuite` | `RunM2VerifySuite` | M2 oturumu (**PASS**) | `MageTower` `pendingPlacement` (`RunM3VerifySuite`) | Studio Play | `IronMiningCamp` `pendingPlacement` testi |
| `MECH-007/008` | Bina Taşıma & Yıkma (`G9.3-A/B`) | `RunG9VerifySuite` (`G9_10`, `G9_11`) | `RunG9VerifySuite` | **Çalıştırılmadı** *(Rojo/statik OK)* | **`RunG9VerifySuite`** | Studio Play | Canlı 3D model taşıma/yıkma & DataStore reload |
| `MECH-046` | İşçi & Asker Terhis (`G9.3-C`) | `RunG9VerifySuite` (`G9_12`) | `RunG9VerifySuite` | **Çalıştırılmadı** *(Rojo/statik OK)* | **`RunG9VerifySuite`** | Studio Play | Canlı yük taşıma + aktif savaş + Düello snapshot izolasyon testi |
| `MECH-009` | Savunma Kuleleri | `RunW5VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite` | `RunW5VerifySuite` | `ArcherTower` M2 (**PASS**); `MageTower` **Çalıştırılmadı** | **`RunM3VerifySuite`** (`MageTower` AoE, parapet LoS) | Studio Play | Canlı `workspace:Raycast` parapet LoS + 4 kule yoğunluğu |
| `MECH-010` | Surlar & Kapılar | **Yok** | **Yok** | — | Mekanik `MISSING` | Kapsam dışı / karar bekliyor | N/A |
| `MECH-011` | Kaynaklar & Bölgeler | `W1/W2`, `RunG7VerifySuite` (`G7_05`) | `RunW4/W5/G5VerifySuite` | `SharedForest/Quarry` M2 (**PASS**); `IronMine` **Çalıştırılmadı** | **`RunG7VerifySuite`**, canlı `IronVein` 40 kap & 90–150 sn respawn | Studio Play | 4 oyunculu eş zamanlı `IronVein` tüketim yarış testi |
| `MECH-012` | İşçiler & Otomasyon | `RunG5VerifySuite`, `RunG5PerfAndBalance` (60 sn) | `RunG54/M2Perf60s` | M2 oturumu (**PASS**) | `IronOre` toplama canlı testi | Studio Play | `IronOre` çok turlu gerçek toplama süresi ölçümü |
| `MECH-013` | Üretim Kampları | `RunW4/W5/G54/G7VerifySuite` | `RunW5PlayableScenario` | `Lumber/Mining` M2 (**PASS**); `IronMiningCamp` **Çalıştırılmadı** | **`RunG7VerifySuite`** (`G7_05`) | Studio Play | `IronMiningCamp` canlı tehdit & teslimat |
| `MECH-014` | Pasif Altın Ekonomisi | `RunP2VerifySuite`, `RunG54VerifySuite`, `RunG8VerifySuite` | `RunP2VerifySuite` | M2 oturumu (**PASS**) | `TradeOutpost` `FlushNow` canlı testi (**`RunG8VerifySuite`**) | Studio Play | `TradeOutpost` terk edilme anında `FlushNow` doğrulaması |
| `MECH-015` | Offline Ekonomi | `TestOfflineMath`, `RunW6VerifySuite` (`T20–T21`) | `RunW6VerifySuite` | M2 oturumu (**PASS**) | G7 `IronOre/Iron` offline=0 canlı kontrol | Studio Play | `Iron` offline=0 açık regresyon maddesi |
| `MECH-016` | Cüzdan & `TradeService` | `RunP2VerifySuite`, `RunG7VerifySuite` (`G7_01..03`) | `RunP2VerifySuite` | 4 kaynak M2 (**PASS**); `TradeService` **Çalıştırılmadı** | **`RunG7VerifySuite`** | Studio Play | `F11` (Merge sonrası Trade dedup temizliği) |
| `MECH-017` | `ProductionService` | `RunG7VerifySuite` (`G7_06..07`), `RunG8VerifySuite` (`G8_01`) | `RunG7VerifySuite` | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG7VerifySuite`**, **`RunG8VerifySuite`**, gerçek DataStore `OutputPending` reload | Studio Play + API Services | `F04` (uzun oturum `deliveredJobIds` bellek sınırı) |
| `MECH-018` | Skill Tree & Teknolojiler | `RunP2/M1/M2/M3/G7VerifySuite` | `RunM2VerifySuite` | İlk 8 düğüm M2 (**PASS**); M3/G7 **Çalıştırılmadı** | **`RunM3VerifySuite`**, **`RunG7VerifySuite`** | Studio Play | `MagicMastery`, `ArcaneEngineering`, 3 Çağ 3 teknolojisi canlı test |
| `MECH-019` | Çağ İlerlemesi (`1→2→3`) | `S4`, `RunG7VerifySuite` (`G7_04`, `G7_10`) | `RunM1VerifySuite` | Çağ 1→2 M2 (**PASS**); Çağ 2→3 **Çalıştırılmadı** | **`RunG7VerifySuite`** | Studio Play | Çağ 3→4 engeli ve bayat `expectedSourceCivId` canlı test |
| `MECH-020` | Merge (`0→1→2→3`) | `RunM1/M2/M3VerifySuite` | `RunM1/M2VerifySuite` | `M1/M2` (**PASS**); `M3` **Çalıştırılmadı** | **`RunM3VerifySuite`**, uyarlanmış `RunM2VerifySuite` (`M2_12`), cross-server | Studio Play + Published Place | Canlı `Merge 2→3`, doğal (seed edilmemiş) süre, cross-server Teleport |
| `MECH-021` | RNG & Shard Kataloğu | `RunG5VerifySuite`, `RunM2RngDist`, `RunM3RngDist` | `RunG5VerifySuite` | 11 banner M2 (**PASS**); M3 2 banner **Çalıştırılmadı** | **`RunM3RngDist`** (Luau `math.random` 10k) | Studio Play | `MageBanner` & `MageTowerBanner` canlı 10k Luau dağılımı |
| `MECH-022..025` | Kral/İşçi/Asker/Bina Koleksiyonu | `RunG5/G53/G54/M2/M3VerifySuite` | `RunG53/G54VerifySuite` | G5..M2 (**PASS**); M3 **Çalıştırılmadı** | **`RunM3VerifySuite`** | Studio Play | `F10` migration tutarlılığı; `EquipItem` Encounter kısıtı (`F12`) |
| `MECH-026` | Ordu & AoE Savaş | `RunW4/M1/G53/M2/M3VerifySuite` | `RunW4/M2VerifySuite` | W4..M2 (**PASS**); M3 **Çalıştırılmadı** | **`RunM3VerifySuite`** (`ApplyAreaDamage`, `provokedChase`), 60 sn M3 perf | Studio Play | Canlı AoE LoS raycast + 60 sn Büyücü performans ölçümü |
| `MECH-027` | A\* Navigasyon & RTS | `G1`, `F1/F2`, `RunW41VerifyRefinements`, `RunM2Perf60s` | `RunW4/M2Perf60s` | M2 oturumu (**PASS**) | `F02` (Boss yakınında `HoldPosition` korunumu) | Studio Play | WorldBoss + RTS `HoldPosition` regresyonu |
| `MECH-028/029` | Kral Yetenekleri & XP/Level | `RunG6VerifySuite` (`G6_01..G6_04`) | — | **Çalıştırılmadı** *(M2 temel Kral PASS)* | **`RunG6VerifySuite`**, canlı Raycast `Dash`, DataStore XP reload | Studio Play + API Services | Canlı `Dash` duvar çarpışması & `AreaStrike` AoE |
| `MECH-030` | PvE Düşmanları | `RunW4/W5/M2/M3/G8VerifySuite` | `RunW4/W5VerifySuite` | W4..M2 (**PASS**); `provokedChase`/`TerritoryGuard` **Çalıştırılmadı** | **`RunM3VerifySuite`**, **`RunG8VerifySuite`** | Studio Play | `TerritoryGuard` manuel respawn izolasyonu |
| `MECH-031/032/033` | Dungeon, BattleTower & Boss | `RunG6VerifySuite` (`G6_00..15`), `RunG7VerifySuite` (`G7_09`) | — | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG6VerifySuite`**, **`RunG7VerifySuite`**, gerçek 5-kat & DataStore | Studio Play + API Services | `F05` belirsiz `SavePlayer` + `VerifyAuthoritativeRecord` canlı turu, başlangıç ekipmanı solo testi |
| `MECH-034` | Sosyal & Düello Daveti | `RunG8VerifySuite` (`G8_02`) | — | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG8VerifySuite`**, 2 istemcili canlı davet/kabul | Studio Play + 2 Players | `F06-A` (`SendDuelInvite` prod bayrak testi) |
| `MECH-035` | Stratejik Bölge Fetihleri | `RunG8VerifySuite` (`G8_03`, `G8_04`) | — | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG8VerifySuite`**, 2 istemcili `Contested` | Studio Play + 2 Players | `F03` (uzaktaki muhafızın terk edilme sayacını tetiklemesi) |
| `MECH-036` | Ordu Düelloları | `RunG8VerifySuite` (`G8_05`, `G8_06`) | — | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG8VerifySuite`**, 180 sn timer/draw, LoS/AoE, 2 istemci | Studio Play + 2 Players | 180 sn zaman aşımı beraberlik/HP-oranı, `IssueDuelCommand` ve `F09` testi |
| `MECH-037` | `StoneGolem` Dünya Bossu | `RunG8VerifySuite` (`G8_07`, `G8_08`) | — | **Çalıştırılmadı** *(yalnızca Rojo/Python)* | **`RunG8VerifySuite`**, canlı `GolemQuake` kaçınma, gerçek DataStore | Studio Play + 2–4 Players + API | **`F01`** (farklı sunucu `rewardId` çakışması), **`F02`** (çift saldırı/RTS ihlali), **`F05`** (Boss-Merge yarışı) |
| `MECH-038` | `NewWorld` & Geçiş Motoru | `RunW6VerifySuite`, `RunM1VerifySuite` | `RunG7VerifySuite` (`G7_10`) | M2 oturumu (**PASS**) | `G7_10` + `G8` geçiş temizlikleri + yayımlanmış cross-server | Studio Play + Published Place | Gerçek `TeleportAsync` cross-server doğrulaması |

---

## 2. Canlı Luau Çalışma Zamanında Doğrulanmamış Kod Blokları Özeti

Aşağıdaki 4 aşama **kodlanmış ve `rojo build` (`EXIT=0`) ile derlenmiştir**, ancak çalışma politikası gereği **henüz gerçek Roblox Studio Play / Luau çalışma zamanında çalıştırılmamıştır**:
1. **M3 (`9cbe106..eb8ca78`):** `Merge 3`, `MageAcademy`, `Mage`, `MageTower`, `ApplyAreaDamage`, `provokedChase`, parapet LoS, `MageBanner`/`MageTowerBanner`, `MagicMastery`/`ArcaneEngineering` → `RunM3VerifySuite`, `RunM3RngDist`, uyarlanmış `RunM2VerifySuite`.
2. **G6 & G6.4 (`9a32872..14d43f9`):** Kral 5 yeteneği, `PlayerLevel/XP`, `EncounterService`, `BanditHideout`, `BattleTower` (5 kat), `GroundSlam`/`Enrage50`, G6.4 geri alma & `VerifyAuthoritativeRecord` → `RunG6VerifySuite`, `RunG7VerifySuite` (`G7_09`).
3. **G7 (`be26353..6b5cab4`):** `Config.RESOURCES` (`IronOre`/`Iron`), `Market` & `TradeService`, `Age 3`, `IronMine`, `IronMiningCamp`, `IronSmelter`, `ProductionService`, 3 Çağ 3 teknolojisi → `RunG7VerifySuite` (`G7_00..G7_10`).
4. **G8 (`6ff2034..cdf2513`):** `ProductionService` `OutputPending`, `SocialService`, `TerritoryService`, `DuelService`, `WorldBossService`, `SharedWorldUI` → `RunG8VerifySuite` (`G8_00..G8_08`).
5. **G9.2 & G9.3 (Teknik Onarımlar & Yönetim Mekanikleri):** `F01–F09`, `F11`, `F12` onarımları + Bina Yıkma (`G9.3-A`), Köy Binası Taşıma (`G9.3-B`), İşçi/Asker Terhis (`G9.3-C`) → `RunG9VerifySuite` (`G9_01..G9_12`).

> Tüm mevcut `docs/TEST_BACKLOG.md` kayıtları korunmuştur; canlı Studio Play oturumu başlatılmadan bu mekaniklerin hiçbiri "canlı doğrulandı" olarak kabul edilmez.
