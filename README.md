# Idle Kingdoms (Roblox / Luau)

RNG & Koleksiyon ile Idle Tycoon mekaniklerini eşit ağırlıkta birleştiren 2.5D çok oyunculu köy kurma, açık dünya kaynak/kamp yönetimi, askeri otomasyon ve medeniyet geliştirme oyunu prototipi.

- **Tasarım Dokümanları:** [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) · [W6_ARCHITECTURE_AND_POLICY.md](docs/W6_ARCHITECTURE_AND_POLICY.md) · [DECISIONS.md](docs/DECISIONS.md) (`DEC-001`..`DEC-033`)
- **Güncel Aşama:** **G5 Tamamlandı (`G5.0`–`G5.4`: Birleşik `ContentCatalog`, Transactional RNG Güvenliği, Kral, İşçi, Asker [Piyade/Süvari] ve Bina [Ev/Kamp] Varyant Koleksiyonları, 6 sekmeli `CollectionUI` & Responsive `TopActionBar`)** — canlı Studio Play'de doğrulandı (`205/205` kabul/regresyon PASS).
- **Sıradaki Aşama:** **Ekonomi/Denge Geçişi / Merge 2 / Canlı 2 İstemci & Mobil QA** *(kullanıcı onayıyla başlatılacak)*.

## Temel Sistemler

- **Dünya, Plot & Kamera:** 4 plot, 12×12 yerel grid, dar FOV izometrik `Scriptable` kamera, `CharacterAutoLoads = false`, dünya-geneli 8 yönlü A\* (`NavigationService`, `[-180, +180]`), korunan ana yollar.
- **Tükenebilir Kaynaklar & Açık Dünya Bölgeleri:** Tükenebilir Ağaç (`50` Odun) ve Kaya (`60` Taş), tükenmez Tarla (`Farm`), `SharedForest` & `SharedQuarry` ortak bölgeleri ve izinli dış dünya üretim kampları (`LumberCamp`, `MiningCamp`, `CampPanel`, `pendingPlacement` güvenli yeniden yerleşim).
- **Ekonomi & Pasif Altın (P2):** Sunucu otoriteli atomik `Wood`, `Stone`, `Food`, `Gold` cüzdanı (`EconomyService`), ana köydeki Evlerden (`Lv.1/2/3`: `5/10/15 Gold/dk`) tek merkezi sunucu döngüsüyle kesirli pasif altın üretimi (`PassiveIncomeService`).
- **Civilization Skill Tree & Ortak Modifier (P1–P2):** Veri odaklı `SkillService` + `ModifierService` + `SkillTreeUI` (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `Taxation`, `TaxEfficiency`) ve veri odaklı bina sınırları.
- **Askeri Otomasyon & Kamp Muhafızları (W4 / W4.1):** Üretim kamplarına muhafız atama (`maks 5/kamp`, `24 stud` savunma yarıçapı, `36 stud` takip sınırı), kontrollü rota geri çekilmesi & sticky hedef taraması, güvenli köy plot kaçınmalı A\* ve RTS sağ tık kamp muhafızlığı.
- **Dünya Tehditleri & Savunma Yapıları (W5):** Bölge yağmacıları (`CampRaiderForest`, `CampRaiderQuarry`), kamp tehdit durum makinesi (`Safe/Threatened/UnderAttack/Recovering`, işçi yükü korunarak üretim kesintisi & otomatik toparlanma), ilk savunma kulesi `ArcherTower` (`1×1`, `80W+60S`, `12` hasar, `1.5 sn`, `24 stud` menzil, maks `2`, merkezi PvE-only kule döngüsü), `24 stud` menzil önizlemesi ve `TowerPanel`.
- **RNG & Koleksiyon (G5.0–G5.4):** Birleşik veri odaklı `ContentCatalog` (7 nadirlik kademesi), 9 RNG banner'ı (`KeepVariantBanner`, `EquipmentBanner`, `KingBanner`, `WorkerBanner`, `InfantryBanner`, `CavalryBanner`, `HouseBanner`, `LumberCampBanner`, `MiningCampBanner`), transactional rollback + `CivilizationRunId` koruması, evrensel Shard açma, bağımsız 6 sekmeli `CollectionUI` ve İşçi/Ordu/İnşa panellerinde varyant seçicileri.
- **Çift Kontrol & Playable King:** Basit + RTS kutu seçimi/sağ tık emir hattı (`UnitCommands`), 2.5D Playable King (`WASD`, `E`, `F`, `K`), Piyade & Okçu, Haydut Kampı PvE.
- **Kalıcı Profil, Geçiş Güvenliği & İlk Merge (W6 / W6.3 / M1):** Schema v7 DataStore (`persistentProfile` vs `activeCivilization`), `Committed | DefinitiveFailure | Unknown` atomik geçiş & önbelleksiz `UpdateAsync` doğrulama, oyuncu bazlı döngü dondurma, atomik offline Food damgası, `Merge 0 → 1` (`MergeService`, `MergePanel`), Merge 1 açılımları (`Stable` 2×2, `Cavalry`, `MiningSpeed`) ve birleşik sunucu erişim kontrolleri (üretim sıfırlama/bypass bayrakları kapalı).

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

## Proje Yapısı (`src/` — 26 Script)

```text
src/
  ReplicatedStorage/Shared/
    ContentCatalog.luau        # G5 birleşik RNG & Koleksiyon kataloğu, nadirlikler ve oran/çekiliş yardımcıları
    Config.luau                # Dünya, bina, kaynak, ekonomi, RNG köprüsü, Skill Tree, W4-M1 tanımları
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
      MergeService.luau        # M1 Merge 0->1 hedef değerlendirme, açılımlar & güvenli Merge koordinasyonu
      StudioTestSuite.luau     # Studio-only izole P2.1..W6/M1/G5 kabul, performans & RNG dağılım test modülü
  StarterPlayer/StarterPlayerScripts/
    CameraController.client.luau
    InputController.client.luau
    HUDController.client.luau
    SkillTreeUI.luau
    CollectionUI.luau
```

## Dokümanlar

- [GAME_DESIGN_V0.3.md](docs/GAME_DESIGN_V0.3.md) — V0.3 Dünya, Kaynak, Skill Tree, Pasif Altın, W4, W5, W6, M1 & G5 tasarımı
- [W6_ARCHITECTURE_AND_POLICY.md](docs/W6_ARCHITECTURE_AND_POLICY.md) — W6.0/W6.3 mimari analiz, dünya oturumu politikası & Roblox API araştırması
- [DECISIONS.md](docs/DECISIONS.md) — Teknik kararlar (`DEC-001`..`DEC-033`)
- [PROJECT_STATUS.md](docs/PROJECT_STATUS.md) — Aşama durumu ve doğrulama kanıtları
- [next.md](next.md) — Güncel dosya envanteri ve sıradaki aşamalar
