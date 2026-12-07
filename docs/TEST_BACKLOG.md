# Idle Kingdoms — Test Backlog (`TEST_BACKLOG.md`)

**Son Güncelleme:** 2026-12-07 (M3 ve G6 kodlama kapsamında tamamlandı; politika gereği canlı Roblox Studio Play doğrulaması sonraki kapsamlı doğrulama oturumuna ertelendi).

## 1. Ertelenen Canlı Studio Play Testleri (M3, G6 & Regresyon)

Tüm M3 ve G6 sunucu testleri [StudioTestSuite.luau](../src/ServerScriptService/Services/StudioTestSuite.luau) içinde hazırdır; sonraki canlı Studio Play oturumunda `StudioTestHook:Invoke(...)` ile çalıştırılacaktır:

| Test / Paket | Hook Eylemi | Kapsam | Durum |
|---|---|---|---|
| G6 Kabul Paketi (`G6_00..G6_15`) | `RunG6VerifySuite` | 4 üretim bayrağı, Kral yetenekleri (`BasicAttack`, `HeavyAttack`, `Dash` engel/sınır, `AreaStrike` AoE, `Guard` %50 DR/istiflenmez), swap cooldown/heal koruması, XP çoklu seviye + Lv.50 tavan + Merge koruması, `CombatContext` izolasyonu, slot kapasitesi + 2. encounter reddi, `BanditHideout` 3 aşama, `Enrage50` tek sefer + `GroundSlam` kaçınma, Encounter ölümü & cleanup, `BattleTower` Merge 1 kilidi/5 kat, mükerrer `rewardId`/bayat `CivilizationRunId` reddi, v7 migration, disconnect cleanup, Merge/NewWorld çakışma reddi, Dungeon sırasında pasif Gold devamı | Studio Play Bekliyor |
| G6 Gerçek DataStore Çıkış-Giriş & 5-Kat Canlı Kule | Studio Play + İzole `IdleKingdoms_Studio_V1` | `playerXP`, `playerLevel`, `highestTowerFloor`, `encounterFirstClears` (`BattleTower_Floor5` tek sefer `+40 Shard` vs tekrar `+5 Shard`), `recentRewardIds`, `encounterCooldowns` (`120 sn` yeniden girişte korunma) | Studio Play Bekliyor |
| M3 Kabul Paketi (`M3_00..M3_16`) | `RunM3VerifySuite` | `Merge 0→1→2→3`, `pendingPlacement` kule reddi, `Merge 4` engeli, `MageAcademy`, `Mage`/`MageTower` erişimi, ortak `ApplyAreaDamage` (tek/çoklu hedef, `maxTargets=4`, eşit mesafe bağ-bozma, NaN/Inf/negatif reddi, katı engel LoS dışlama, tekil ölüm ödülü), kule kendi-modelini-engellememe LoS, ayrılmış oyuncu kulesi blokajı, `MagicMastery`/`ArcaneEngineering` kapsam izolasyonu, DataStore reload & `NewWorld` sıfırlama | Studio Play Bekliyor |
| M3 Canlı Luau 10.000 RNG | `RunM3RngDist` | `MageBanner` & `MageTowerBanner` Luau `math.random` 10.000 örnek dağılımı | Studio Play Bekliyor *(offline Python Monte Carlo yapıldı)* |
| M2 Uyarlanmış Regresyon (`M2-12`) | `RunM2VerifySuite` | `M2_12_merge3Blocked` uyarlaması (`nextMerge=3` + izole M2-only fixture) dahil `30/30` doğrulama + mob menzil-dışı karşılık verme kontrolü | Studio Play Bekliyor |
| Önceki Regresyonlar | `RunP2VerifySuite`, `RunP21VerifyPlotAndSaveSafety`, `RunW4VerifySuite`, `RunW5VerifySuite`, `RunW6VerifySuite`, `RunM1VerifySuite`, `RunG5VerifySuite`, `RunG53VerifySuite`, `RunG54VerifySuite` | M3 + G6 sonrası tam regresyon (`206+` test) | Studio Play Bekliyor |
| M3 & G6 60 sn Canlı NPC / Encounter Performansı | *(Eklenecek / `RunM2Perf60s` uzantısı)* | `20` işçi + `10` asker (Büyücüler dahil) + `ArcherTower` & `MageTower` AoE + aktif Encounter arenası altında `60 sn` gerçek frame/CPU/path ölçümü | Studio Play Bekliyor |
| Gerçek 2 İstemci & Mobil / Manuel UI QA | Roblox Studio Test Server + Device Emulator | 2 eşzamanlı oyuncu, manuel tıklama UI QA (Yetenek çubuğu + `EncounterPanel` + kamera arena takibi), dar mobil ekran düzeni | Ertelendi |
| Yayımlanmış Sunucu Cross-Server Teleport | Published Place | Gerçek `TeleportService` + üretimde `NewWorld`/`Merge` açılım onayı | Ertelendi *(bayraklar kapalı)* |

## 2. M3 & G6 Denge & Tasarım Takip Notları (Ertelenen Revizyon)
- **G6 `BanditHideout` Tekrar Shard Arbitrajı:** Geçici değerlerle `BanditHideout` (`15 Shard / ~2.5 dk = 6.0 Shard/dk`) tekrarında `BattleTower` tekrarından (`5 Shard / ~2.75 dk = 1.82 Shard/dk`) daha yüksek Shard hızı verir; canlı testte `BanditHideout` tekrar Shard düşüşü veya cooldown ayarı değerlendirilmelidir.
- **G6 Başlangıç Ekipmanı Solo Denge:** `BanditHideout` Aşama 1–2 spawn mesafeleri ve açılış vuruş gecikmeleri kademelendirildi; gerçek oynanışta `WoodenSword + LeatherArmor` ile solo tamamlama oranı doğrulanmalıdır.
- **M3 Toplam Savunma Kulesi Yoğunluğu (Bölüm 8):** `ArcherTower` (`maks 2`) ve `MageTower` (`maks 2`) ayrı kapasitelere sahiptir (toplam `4` kule). İleride küresel savunma sınırı (`GlobalDefenseCap`) değerlendirilmelidir.
- **Önceki Açık Denge Notları:** Ucuz banner duplicate Shard arbitrajı, doğal Merge 1/2/3 erişim süreleri, savunmasız kamp kesinti oranı, `Longbow`/`Frost` aggro-karşılık dengesi.
