# Idle Kingdoms (Roblox / Luau)

RNG & Koleksiyon ile Idle Tycoon mekaniklerini eşit ağırlıkta birleştiren 2.5D çok oyunculu köy kurma, açık dünya kaynak/kamp yönetimi, askeri otomasyon ve medeniyet geliştirme oyunu prototipi.

- **Tasarım Dokümanları:** [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) · [G8_IMPLEMENTATION_PLAN.md](docs/G8_IMPLEMENTATION_PLAN.md) · [W6_ARCHITECTURE_AND_POLICY.md](docs/W6_ARCHITECTURE_AND_POLICY.md) · [DECISIONS.md](docs/DECISIONS.md) (`DEC-001`..`DEC-048`) · [TEST_BACKLOG.md](docs/TEST_BACKLOG.md)
- **Güncel Aşama:** **G8 — Shared World, Territory Conquest & Social PvP Uygulandı (`G8.0` `ProductionService` `OutputPending` + `SocialService`, `G8.1` Stratejik Bölge Fetihleri, `G8.2` Karşılıklı Onaylı Kayıpsız Ordu Düelloları, `G8.3` `StoneGolem` Dünya Bossu & Katkı Ödülleri)** — `rojo build` + statik/geometri/offline kontroller tamamlandı; 7/7 üretim güvenlik bayrağı kapalı; canlı Studio Play doğrulamaları [TEST_BACKLOG.md](docs/TEST_BACKLOG.md)'ye kaydedildi.
- **Sıradaki Aşama:** **Kapsamlı Studio Play Doğrulama Oturumu (M3 + G6/G6.4 + G7 + G8 + Regresyon + 60 sn Perf) / Denge Revizyonu / G9** *(kullanıcı incelemesi ve onayı bekleniyor)*.

## Temel Sistemler

- **Dünya, Plot & Kamera:** 4 plot, 12×12 yerel grid, dar FOV izometrik `Scriptable` kamera, `CharacterAutoLoads = false`, dünya-geneli 8 yönlü A\* (`NavigationService`, `[-180, +180]`), korunan ana yollar.
- **Tükenebilir Kaynaklar & Açık Dünya Bölgeleri:** Tükenebilir Ağaç (`50` Odun) ve Kaya (`60` Taş), tükenmez Tarla (`Farm`), `SharedForest` & `SharedQuarry` ortak bölgeleri ve izinli dış dünya üretim kampları (`LumberCamp`, `MiningCamp`, `CampPanel`, `pendingPlacement` güvenli yeniden yerleşim).
- **Ekonomi & Pasif Altın (P2):** Sunucu otoriteli atomik `Wood`, `Stone`, `Food`, `Gold` cüzdanı (`EconomyService`), ana köydeki Evlerden (`Lv.1/2/3`: `5/10/15 Gold/dk`) tek merkezi sunucu döngüsüyle kesirli pasif altın üretimi (`PassiveIncomeService`).
- **Civilization Skill Tree & Ortak Modifier (P1–M2):** Veri odaklı `SkillService` + `ModifierService` + `SkillTreeUI` (`WoodGatherSpeed`, `MiningSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `Taxation`, `TaxEfficiency`, Military: `ArcheryDamage`, `TowerEngineering`) ve veri odaklı bina sınırları.
- **Askeri Otomasyon, Menzilli Savaş & Kamp Muhafızları (W4 / M2):** Üretim kamplarına muhafız atama (`maks 5/kamp`, `24 stud` savunma yarıçapı, `36 stud` takip sınırı), `ArcheryRange` (`2×2`, `+4` ordu, `MinMerge=2`), menzilli Okçu savaşı & sınırlı Raycast görüş hattı (`HasRangedLineOfSight`), güvenli köy plot kaçınmalı A\* ve RTS sağ tık kamp muhafızlığı.
- **Dünya Tehditleri & Savunma Yapıları (W5 / M2):** Bölge yağmacıları (`CampRaiderForest`, `CampRaiderQuarry`), kamp tehdit durum makinesi (`Safe/Threatened/UnderAttack/Recovering`), `ArcherTower` (`1×1`, `80W+60S`, doğal `MinMerge=2` erişimi, 5 kule varyantı, ortak `2/2` sınır, merkezi PvE-only kule döngüsü), seçili varyanta göre dinamik menzil önizlemesi ve `TowerPanel`.
- **RNG & Koleksiyon (G5.0–M2.2):** Birleşik veri odaklı `ContentCatalog` (7 nadirlik kademesi), 11 RNG banner'ı (`KeepVariantBanner`, `EquipmentBanner`, `KingBanner`, `WorkerBanner`, `InfantryBanner`, `CavalryBanner`, `ArcherBanner`, `HouseBanner`, `LumberCampBanner`, `MiningCampBanner`, `ArcherTowerBanner`), transactional rollback + `CivilizationRunId` koruması, evrensel Shard açma, bağımsız 6 sekmeli `CollectionUI` (`Okçu (M2)` & `Okçu Kulesi (M2)` alt sekmeleri dahil) ve İşçi/Ordu/İnşa panellerinde varyant seçicileri.
- **Çift Kontrol & Playable King:** Basit + RTS kutu seçimi/sağ tık emir hattı (`UnitCommands`), 2.5D Playable King (`WASD`, `E`, `F`, `K`), Piyade, Süvari & Okçu, Haydut Kampı PvE.
- **Kalıcı Profil, Geçiş Güvenliği & Çok Seviyeli Merge (W6 / M1 / M2):** Schema v7 DataStore (`persistentProfile` vs `activeCivilization`, `recentTransitionIds`), `Committed | DefinitiveFailure | Unknown` atomik geçiş & önbelleksiz `UpdateAsync` doğrulama, oyuncu bazlı döngü dondurma, atomik offline Food damgası, veri odaklı `Merge 0 → 1 → 2` (`MergeService`, `MergePanel`, `Merge 3` kapalı), Merge 1 (`Stable`, `Cavalry`, `MiningSpeed`) ve Merge 2 (`ArcheryRange`, `Archer`, `ArcherTower`, `ArcherBanner`, `ArcherTowerBanner`, `ArcheryDamage`, `TowerEngineering`) açılımları (üretim sıfırlama/bypass bayrakları kapalı).

## Geliştirme Ortamı ve Çalıştırma

- **Platform:** Roblox Studio `0.749.0.7491426` (Luau)
- **Kaynak & Senkronizasyon:** `src/` + `default.project.json` tek doğruluk kaynağıdır; **`Rojo 7.7.1`** (`%LOCALAPPDATA%\Rojo\bin\rojo.exe`) ile canlı senkronizasyon (`rojo serve`) ve `.rbxlx` derleme (`rojo build`) yapılır.

### Studio'da Test Etme

1. Proje kökünde `rojo serve` çalıştırın ve Roblox Studio'da `Kingdom İdle` (`placeId: 87777069132474`) projesini açıp `Plugins → Rojo → Connect` ile bağlayın.
2. **Tek oyuncu testi (`Play / F5`):**
   - **Kamera:** Sağ/orta tık sürükleme veya `WASD` pan, fare tekerleği zoom, `H` / `[Köye Dön]`.
   - **Kral Kontrolü:** `K` ile aç/kapat, `WASD` yürü, `E` kaynak topla, `F` saldır.
   - **Mod & Paneller:** `Mod: Basit / RTS`, `[İnşa]`, `[İşçiler]` (varyant seçici dahil), `[Ordu]`, `[Yetenekler]`, `[Koleksiyon]`, `[RNG]`, `[Ekipman]`, `[Rekabet]`, `[Dünya]`, `[Merge]`, kamp tıklayınca `CampPanel`.
3. **İki oyunculu & Mobil Test:** `Test → Clients and Servers → 2 Players` ve `Test → Device`.

## Proje Yapısı (`src/` — 36 Script)

```text
src/
  ReplicatedStorage/Shared/
    ContentCatalog.luau        # G5/M2/M3 birleşik RNG & Koleksiyon kataloğu
    EncounterCatalog.luau      # G6 izole arena slotları, düşmanlar, boss yetenekleri, BanditHideout & BattleTower
    RecipeCatalog.luau         # G7.2 veri odaklı üretim tarifleri (SmeltIron) ve süre/hız sınırları
    Config.luau                # Dünya, kaynak kataloğu, çağlar (1–3), ticaret, bina, kral yetenekleri, Skill/Tech & Merge
    GridMath.luau              # 12x12 yerel grid <-> dünya koordinat dönüşümleri
    UnitCommands.luau          # Ortak birim emir sözleşmesi ve doğrulama
  ServerScriptService/
    Bootstrap.server.luau      # Sunucu yaşam döngüsü, oturum/init korumalı Remote'lar, 120 sn kayıt
    Services/
      PlotService.luau         # 4 plot tahsisi, 12x12 grid, korunan yollar, engel senkronu
      NavigationService.luau   # Dünya-geneli 8 yönlü A*, FollowPath ve rota sayaçları
      ResourceService.luau     # Tükenebilir/tükenmez kaynaklar ve ortak bölgeler
      EconomyService.luau      # Atomik Wood/Stone/Food/Gold cüzdanı ve doğrulama
      SkillService.luau        # Veri odaklı Civilization Skill Tree
      ModifierService.luau     # Ortak additive/bounded stat modifier katmanı (+ W4 askeri kancalar)
      BuildingService.luau     # Ana köy binaları (Ev Lv.1-3, Kışla) ve açık dünya kampları
      PassiveIncomeService.luau# Merkezi pasif altın üretimi (kesirli birikim + FlushNow)
      UnitService.luau         # İşçi simülasyonu, kamp otomasyonu, WaitingForDropoff yük koruması
      CombatService.luau       # Piyade/Okçu, W4 kamp muhafızları, çok hedefli moblar ve Haydut Kampı
      KingService.luau         # 2.5D Playable King hareketi, toplama ve savaş
      RNGService.luau          # Genel Roll tabloları, Shard açma ve ekipman kuşanma
      PlayerStateService.luau  # Schema v7 DataStore (PersistentProfile + ActiveCivilization), migration & Studio izolasyonu
      WorldSessionService.luau # Mantıksal WorldRunId/CivilizationRunId, oyuncu bazlı dondurma & atomik geçiş hattı
      MergeService.luau        # M1–M3 Merge 0->1->2->3 hedef değerlendirme & güvenli Merge koordinasyonu
      EncounterService.luau    # G6/G6.4 ortak Dungeon & BattleTower koordinasyonu, boss yetenekleri & sertleştirilmiş ödül güvenliği
      TradeService.luau        # G7.1 Ticaret Merkezi (Market) sabit paket NPC alım/satım & dedup güvenliği
      ProductionService.luau   # G7.2/G8.0 merkezi tarif işleme (IronSmelter), OutputPending teslimat güvenliği & kalıcılık
      SocialService.luau       # G8.0 aktif oyuncu listesi, 10 kategori karşılaştırma & 30 sn düello davet sistemi
      TerritoryService.luau    # G8.1 4 stratejik karakol, PvE muhafızları, 20 sn fetih, terk edilme & bölge bonusları
      DuelService.luau         # G8.2 karşılıklı onaylı, kayıpsız, izole arena ordu düelloları (ALLOW_PVP_IN_PROD=false)
      WorldBossService.luau    # G8.3 StoneGolem ortak dünya bossu, overkill'siz katkı & tek-oyuncu ödül güvenliği
      StudioTestSuite.luau     # Studio-only izole P2.1..M3, G6, G7 & G8 kabul, performans & RNG dağılım test modülü
  StarterPlayer/StarterPlayerScripts/
    CameraController.client.luau
    InputController.client.luau
    HUDController.client.luau
    SkillTreeUI.luau
    CollectionUI.luau
    SharedWorldUI.luau         # G8 minimum işlevsel Sosyal / Bölge / Düello / Dünya Bossu istemci paneli
```

## Dokümanlar

- [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) — V0.3 Dünya, Kaynak, Skill Tree, Pasif Altın, W4, W5, W6, M1 & G5 tasarımı
- [W6_ARCHITECTURE_AND_POLICY.md](docs/W6_ARCHITECTURE_AND_POLICY.md) — W6.0/W6.3 mimari analiz, dünya oturumu politikası & Roblox API araştırması
- [DECISIONS.md](docs/DECISIONS.md) — Teknik kararlar (`DEC-001`..`DEC-048`)
- [PROJECT_STATUS.md](docs/PROJECT_STATUS.md) — Aşama durumu ve doğrulama kanıtları
- [TEST_BACKLOG.md](docs/TEST_BACKLOG.md) — Ertelenen Studio Play, çok istemcili & mobil doğrulama listesi
- [next.md](next.md) — Güncel dosya envanteri ve sıradaki aşamalar
