# Idle Kingdoms (Roblox / Luau)

RNG & Koleksiyon ile Idle Tycoon mekaniklerini eşit ağırlıkta birleştiren 2.5D çok oyunculu köy kurma, açık dünya kaynak/kamp yönetimi ve medeniyet geliştirme oyunu prototipi.

- **Tasarım Dokümanları:** [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) · [DECISIONS.md](docs/DECISIONS.md) (`DEC-001`..`DEC-019`)
- **Güncel Aşama:** **P1.1 (Regression Fix) & P2 (Passive Gold Economy)** tamamlandı ve canlı Studio Play'de doğrulandı.
- **Sıradaki Aşama:** **W4–W5** (Ordu, Kamp Koruması & Savunma Kuleleri — kullanıcı onayıyla başlatılacak).

## Temel Sistemler

- **Dünya, Plot & Kamera:** 4 plot, 12×12 yerel grid, dar FOV izometrik `Scriptable` kamera, `CharacterAutoLoads = false`, dünya-geneli 8 yönlü A\* (`NavigationService`, `[-180, +180]`), korunan ana yollar.
- **Tükenebilir Kaynaklar & Açık Dünya Bölgeleri:** Tükenebilir Ağaç (`50` Odun) ve Kaya (`60` Taş), tükenmez Tarla (`Farm`), `SharedForest` & `SharedQuarry` ortak bölgeleri ve izinli dış dünya üretim kampları (`LumberCamp`, `MiningCamp`, `CampPanel`, `pendingPlacement` güvenli yeniden yerleşim).
- **Ekonomi & Pasif Altın (P2):** Sunucu otoriteli atomik `Wood`, `Stone`, `Food`, `Gold` cüzdanı (`EconomyService`), ana köydeki Evlerden (`Lv.1/2/3`: `5/10/15 Gold/dk`) tek merkezi sunucu döngüsüyle kesirli pasif altın üretimi (`PassiveIncomeService`).
- **Civilization Skill Tree & Ortak Modifier (P1–P2):** Veri odaklı `SkillService` + `ModifierService` + `SkillTreeUI` (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `Taxation`, `TaxEfficiency`) ve veri odaklı bina sınırları.
- **RNG & Koleksiyon:** Ana Kale varyantları (`KeepVariantBanner`) + Kral silah/zırh ekipmanları (`EquipmentBanner`), Shard ile doğrudan açma ve Slime ganimeti.
- **Çift Kontrol & Playable King:** Basit + RTS kutu seçimi/sağ tık emir hattı (`UnitCommands`), 2.5D Playable King (`WASD`, `E`, `F`, `K`), Piyade & Okçu, Haydut Kampı & `Slime_1` PvE savaşı.
- **Kalıcı Kayıt:** Schema v5 DataStore, atomik `UpdateAsync` oturum kilidi + `saveRevision`, yükleme/oturum doğrulaması ve Studio izolasyonu (`IdleKingdoms_Studio_V1`).

## Geliştirme Ortamı ve Çalıştırma

- **Platform:** Roblox Studio `0.749.0.7491426` (Luau)
- **Kaynak & Senkronizasyon:** `src/` + `default.project.json` tek doğruluk kaynağıdır; **`Rojo 7.7.1`** (`%LOCALAPPDATA%\Rojo\bin\rojo.exe`) ile canlı senkronizasyon (`rojo serve`) ve `.rbxlx` derleme (`rojo build`) yapılır.

### Studio'da Test Etme

1. Proje kökünde `rojo serve` çalıştırın ve Roblox Studio'da `Kingdom İdle` (`placeId: 87777069132474`) projesini açıp `Plugins → Rojo → Connect` ile bağlayın.
2. **Tek oyuncu testi (`Play / F5`):**
   - **Kamera:** Sağ/orta tık sürükleme veya `WASD` pan, fare tekerleği zoom, `H` / `[Köye Dön]`.
   - **Kral Kontrolü:** `K` ile aç/kapat, `WASD` yürü, `E` kaynak topla, `F` saldır.
   - **Mod & Paneller:** `Mod: Basit / RTS`, `[İnşa]`, `[İşçiler]`, `[Ordu]`, `[Yetenekler]`, `[RNG]`, `[Ekipman]`, `[Rekabet]`.
3. **İki oyunculu & Mobil Test:** `Test → Clients and Servers → 2 Players` ve `Test → Device`.

## Proje Yapısı (`src/` — 21 Script)

```text
src/
  ReplicatedStorage/Shared/
    Config.luau                # Dünya, bina, kaynak, ekonomi, RNG ve Skill Tree tanımları
    GridMath.luau              # 12x12 yerel grid <-> dünya koordinat dönüşümleri
    UnitCommands.luau          # Ortak birim emir sözleşmesi ve doğrulama
  ServerScriptService/
    Bootstrap.server.luau      # Sunucu yaşam döngüsü, oturum korumalı Remote'lar, 120 sn kayıt
    Services/
      PlotService.luau         # 4 plot tahsisi, 12x12 grid, korunan yollar, engel senkronu
      NavigationService.luau   # Dünya-geneli 8 yönlü A* ve FollowPath
      ResourceService.luau     # Tükenebilir/tükenmez kaynaklar ve ortak bölgeler
      EconomyService.luau      # Atomik Wood/Stone/Food/Gold cüzdanı ve doğrulama
      SkillService.luau        # Veri odaklı Civilization Skill Tree
      ModifierService.luau     # Ortak additive/bounded stat modifier katmanı
      BuildingService.luau     # Ana köy binaları (Ev Lv.1-3, Kışla) ve açık dünya kampları
      PassiveIncomeService.luau# Merkezi pasif altın üretimi (kesirli birikim + FlushNow)
      UnitService.luau         # İşçi simülasyonu, kamp otomasyonu, WaitingForDropoff yük koruması
      CombatService.luau       # Piyade/Okçu, Haydut Kampı ve Slime_1 PvE savaşı
      KingService.luau         # 2.5D Playable King hareketi, toplama ve savaş
      RNGService.luau          # Genel Roll tabloları, Shard açma ve ekipman kuşanma
      PlayerStateService.luau  # Schema v5 DataStore, oturum kilidi ve Studio izolasyonu
  StarterPlayer/StarterPlayerScripts/
    CameraController.client.luau
    InputController.client.luau
    HUDController.client.luau
    SkillTreeUI.luau
```

## Dokümanlar

- [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) — V0.3 Dünya, Kaynak, Skill Tree ve Pasif Altın tasarımı
- [DECISIONS.md](docs/DECISIONS.md) — Teknik kararlar (`DEC-001`..`DEC-019`)
- [PROJECT_STATUS.md](docs/PROJECT_STATUS.md) — Aşama durumu ve doğrulama kanıtları
- [next.md](next.md) — Güncel dosya envanteri ve sıradaki aşamalar
