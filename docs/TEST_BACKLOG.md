# Idle Kingdoms — Test Backlog (`TEST_BACKLOG.md`)

**Son Güncelleme:** 2026-12-07 (M3 tamamlandı; politika gereği canlı Roblox Studio Play doğrulaması sonraki kapsamlı doğrulama oturumuna ertelendi).

## 1. Ertelenen Canlı Studio Play Testleri (M3 & Regresyon)

Tüm M3 sunucu testleri [StudioTestSuite.luau](../src/ServerScriptService/Services/StudioTestSuite.luau) içinde hazırdır; sonraki canlı Studio Play oturumunda `StudioTestHook:Invoke(...)` ile çalıştırılacaktır:

| Test / Paket | Hook Eylemi | Kapsam | Durum |
|---|---|---|---|
| M3 Kabul Paketi (`M3_00..M3_16`) | `RunM3VerifySuite` | `Merge 0→1→2→3`, `pendingPlacement` kule reddi, `Merge 4` engeli, `MageAcademy`, `Mage`/`MageTower` erişimi, ortak `ApplyAreaDamage` (tek/çoklu hedef, `maxTargets=4`, eşit mesafe bağ-bozma, NaN/Inf/negatif reddi, katı engel LoS dışlama, tekil ölüm ödülü), kule kendi-modelini-engellememe LoS, ayrılmış oyuncu kulesi blokajı, `MagicMastery`/`ArcaneEngineering` kapsam izolasyonu, DataStore reload & `NewWorld` sıfırlama | Studio Play Bekliyor |
| M3 Canlı Luau 10.000 RNG | `RunM3RngDist` | `MageBanner` & `MageTowerBanner` Luau `math.random` 10.000 örnek dağılımı | Studio Play Bekliyor *(offline Python Monte Carlo yapıldı)* |
| M2 Uyarlanmış Regresyon (`M2-12`) | `RunM2VerifySuite` | `M2_12_merge3Blocked` uyarlaması (`nextMerge=3` + izole M2-only fixture) dahil `30/30` doğrulama + mob menzil-dışı karşılık verme kontrolü | Studio Play Bekliyor |
| Önceki Regresyonlar | `RunP2VerifySuite`, `RunP21VerifyPlotAndSaveSafety`, `RunW4VerifySuite`, `RunW5VerifySuite`, `RunW6VerifySuite`, `RunM1VerifySuite`, `RunG5VerifySuite`, `RunG53VerifySuite`, `RunG54VerifySuite` | M3 sonrası tam regresyon (`206+` test) | Studio Play Bekliyor |
| M3 60 sn Canlı NPC Performansı | *(Eklenecek / `RunM2Perf60s` uzantısı)* | `20` işçi + `10` asker (Büyücüler dahil) + `ArcherTower` & `MageTower` AoE altında `60 sn` gerçek frame/CPU/path ölçümü | Studio Play Bekliyor |
| Gerçek 2 İstemci & Mobil / Manuel UI QA | Roblox Studio Test Server + Device Emulator | 2 eşzamanlı oyuncu, manuel tıklama UI QA, dar mobil ekran düzeni | Ertelendi |
| Yayımlanmış Sunucu Cross-Server Teleport | Published Place | Gerçek `TeleportService` + üretimde `NewWorld`/`Merge` açılım onayı | Ertelendi *(bayraklar kapalı)* |

## 2. M3 Denge & Tasarım Takip Notları (Ertelenen Revizyon)
- **Toplam Savunma Kulesi Yoğunluğu (Bölüm 8):** `ArcherTower` (`maks 2`) ve `MageTower` (`maks 2`) ayrı kapasitelere sahiptir (toplam `4` kule). İleride yeni kule türleri eklendiğinde ortak küresel savunma sınırı (`GlobalDefenseCap`) veya bölge-bazlı yoğunluk sınırı gereksinimi değerlendirilmelidir.
- **Önceki Açık Denge Notları:** Ucuz banner duplicate Shard arbitrajı, doğal Merge 1/2/3 erişim süreleri, savunmasız kamp kesinti oranı, `Longbow`/`Frost` aggro-karşılık dengesi (M3.1'de `provokedChase` ile mob tepkisi eklendi; canlı Studio'da ölçülecek).
