# Idle Kingdoms — Oyun Tasarımı V0.3
## Dynamic World, Resource Economy, Outposts & Merge Progression

**Sürüm:** 0.3 · 6 Aralık 2026  
**Önceki Referanslar:** `Idle_Kingdoms_Proje_Tasarimi_V0.1.md`, `docs/GAME_DESIGN_V0.2.md`  
**Not:** G4 (Playable King Equipment) kodu korunur; W0–W1 dünya ve tükenebilir kaynak temeli önceliklendirilmiştir.

## 1. Dünya & İnşaat Mimarisi (W0 Kararı)
- **Seçilen Yaklaşım (Prototip için Yaklaşım 1):**
  - **Ana Köy:** Oyuncunun güvenli başlangıç ve merkez yerleşimi (Kale, Ev, Depo, Kışla, Sur, Kule, sınırlı başlangıç kaynakları).
  - **Ortak Açık Dünya:** Ormanlar, taş/maden bölgeleri, nadir kaynaklar, PvE düşmanları (`Slime`, düşman kampları) ve **izinli dış dünya üretim kampları** (Oduncu Kampı, Madenci Kampı, Savunma Kulesi).
  - **Koruma Kuralı:** İnşaat gridi, navigasyon gridi (`NavigationService`) ve arazi sahipliği birbirinden ayrıdır. Korunan dünya yolları ve başka oyuncuların başlangıç alanları kapatılamaz.

## 2. Tükenebilir Doğal Kaynaklar (W1)
- Her ağaç/kaya bağımsız sunucu varlığıdır (`ResourceService`):
  - **Ağaç (`Tree`):** `50` Odun kapasite, `60–120 sn` sonra uygun boş noktada yeni kimlikle (`Tree_<seq>`) yeniden doğar.
  - **Kaya (`Rock`):** `60` Taş kapasite, `75–120 sn` yeniden doğuş.
  - **Tarla (`Farm`):** Tükenmez düzenli gıda üretimi (`depletable = false`).
- **Kapasite & Bonus Kuralı:** Kral ve NPC'ler aynı fiziksel kapasiteyi atomik olarak tüketir (`remaining >= 0`, asla 50 temel odunu aşmaz). RNG üretim çarpanı (`productionMult`) fiziksel kapasiteyi değil teslim edilen kazancı etkiler.

## 3. Kalıcı Oyuncu Profili vs Dünya Oturumu (`WorldRunId`)
| Katman | Saklanan Veriler | Yaşam Döngüsü |
|---|---|---|
| **Kalıcı Oyuncu Profili** | Oyuncu seviyesi, `mergeCount`, `mergeUnlocks`, RNG koleksiyonları (Ana Bina, Ekipman, gelecekte NPC/Asker/Kral), başarımlar | Dünya değişse de, Merge yapılsa da korunur. |
| **Dünya Oturumu (`WorldRunId`)** | Kaynaklar, ana köy binaları/seviyeleri, mevcut çağ, yetiştirilmiş işçiler/askerler, üretim kampları, fethedilen kamplar | Bağlantı kopmasında korunur; bilinçli yeni dünya veya Merge ile sıfırlanır. |

- **Önerilen `WorldRunId` Mimarisi (W6 için):** Mevcut `DataStoreService` (`SCHEMA_VERSION = 3`) içinde `permanent` ve `activeWorldRun = { worldRunId, ... }` ayrımı. İlk aşamada `MemoryStoreService` veya `TeleportService` zorunlu değildir; bağlantı kopması mevcut `UpdateAsync` + `saveRevision` kilidiyle kurtarılır.

## 4. Merge, Çağ, Seviye ve RNG Ayrımı
- **Merge:** Kalıcı yeni mekanik ve içerik erişimi (Süvari, Okçu, Büyücü, Kuşatma, Kuleler).
- **Çağ:** Mevcut dünyadaki teknolojik ilerleme (`Yerleşim → Krallık`).
- **Seviye:** Bina/birim/oyuncu gelişimi.
- **RNG:** Nadir varyantlar ve bonuslar (normal gelişimi kilitlemez).
- **Ortak Erişim Koşulu:** Veri odaklı `unlockRequirements = { minMerge, minAge, requiredBuilding, requiredCollection }`.

---

## 5. V0.3 Ek Tasarım — Civilization Skill Tree & Merge Ayrımı
*(Tüm sayısal ekonomi değerleri **geçici / provisional** olarak işaretlenmiştir; denge testleriyle güncellenecektir.)*

- **Civilization Skill Tree (Dünya Bazlı):** Yalnızca Kral'a özel RPG ağacı değildir; medeniyetin üretim, inşaat kapasitesi, ekonomi, ordu ve RNG/şans verimini geliştirir. Yeni bir medeniyet/dünya başlatıldığında veya Merge yapıldığında **sıfırlanır** (`activeWorldRun.skills`).
- **Merge Progression (Kalıcı):** Yeni birim/bina türleri, yeni Skill Tree dalları, yeni teknolojiler, yeni RNG tabloları ve kalıcı başlangıç avantajlarını açar (`permanent.mergeUnlocks`).

## 6. Skill Tree Kategorileri & Veri Odaklı Şema
- **Kategoriler:** `Production`, `Construction`, `Economy`, `Military`, `Luck`.
- **Veri Odaklı Düğüm Şeması (`Config.SKILLS` — planlı):**
  - `id`, `category`, `maxLevel`, `prerequisites`, `unlockRequirements` (Merge/Çağ/Bina), `costPerLevel`, `modifiers = { { scope, stat, op, valuePerLevel } }`.
- **Üretim Yükseltmeleri:** `WoodGatherSpeed`, `MiningSpeed`, `FoodGatherSpeed`, `WorkerMoveSpeed`, `WorkerCarryCapacity`, `CampProductionEfficiency`, `RareResourceChance`.
- **Tükenebilir Kaynak Kuralı:** Üretim ve taşıma yükseltmeleri `ResourceService` fiziksel kapasitesini (örn. `50` Odun) asla aşmaz; yalnızca toplama hızını, sefer başına taşınan miktarı veya teslimat bonusunu etkiler.

## 7. Veri Odaklı Bina Sınırları & Kavram Ayrımı
- **Başlangıç Bina Sınırları *(geçici)*:** `House: 3`, `Barracks: 1`, `LumberCamp: 1`, `MiningCamp: 1`.
- Sınırlar `Config` üzerinden veri odaklı tanımlanır, Skill Tree (`HouseCapacity` vb.) ile artırılır ve **grid doluluğu / arazi sahipliğinden bağımsız** olarak sunucuda (`BuildingService`) doğrulanır.
- **Bina Kavram Ayrımı:** Her yapı şu eksenlerde ayrıştırılır: `BuildingType`, `BuildingVariant` (RNG kozmetik/bonus), `BuildingLevel`, `Age`, `Rarity`, `Owner`, `WorldRunId`.

## 8. Altın (`Gold`) & Merkezi Pasif Altın Ekonomisi (P2 — Uygulandı)
- **Yeni Para Birimi:** `Gold` (`EconomyService` cüzdanında `Wood`, `Stone`, `Food` ile birlikte; yeni oyuncular ve `Gold` alanı olmayan eski kayıtlar `0` ile başlar).
- **Pasif Altın Üretimi *(geçici)*:** Ana güvenli köydeki inşa edilmiş Evler `Taxation` (Vergi Sistemi) açıldığında pasif altın üretir (`House Lv.1: 5/dk`, `Lv.2: 10/dk`, `Lv.3: 15/dk`). Tanım `Config.BUILDINGS[id].passiveIncome` üzerinden veri odaklıdır; gelecekte `Market`, `Treasury`, `Bank` eklenebilir.
- **Economy Skill Tree (P2):**
  - `Taxation` (Vergi Sistemi, Maks Lv.1): `60 Odun + 40 Taş` (Altın gerektirmez) — pasif altın üretimini açar.
  - `TaxEfficiency` (Vergi Verimliliği, Maks Lv.5, Ön koşul: `Taxation Lv.1`): Seviye başına `+%10` pasif altın (maks `+%50`), maliyet `100 × hedef seviye Altın`.
- **Bonus Ayrımı:** Mevcut RNG `productionMult` bonusu doğal kaynak toplamaya aittir ve pasif `Gold` üretimine kendiliğinden uygulanmaz.
- **Performans & AFK / Çevrim Dışı Kuralı:** Bina başına döngü yoktur; tüm pasif altın tek merkezi `PassiveIncomeService` döngüsünde kesirli birikimle (tick aralığından bağımsız) hesaplanır. Oyuncu sunucuda aktif veya AFK olduğu sürece üretim sürer; sunucudan ayrıldığında durur. **Offline `Gold` üretimi P2'de kapalıdır** (W6 `WorldRunId` aşamasında yeniden değerlendirilecektir); mevcut `ALLOW_DEPLETABLE = false` ve `Food` offline kuralları korunur.

## 9. Ortak Modifier Mimarisi
- Skill Tree, RNG varyantları, Kral ekipmanı ve Merge bonusları tek bir ortak modifier katmanı üzerinden toplanır:
  - **Kapsamlar (`scope`):** `Global`, `Worker`, `Soldier`, `King`, `Building`, `ResourceType`, `ProductionCamp`, `Economy`.
  - **Kural:** Aşırı üssel patlamayı önlemek için varsayılan birleştirme **toplamsal (additive)** ve üst sınırlı (**bounded**) olarak tasarlanır; servisler (`UnitService`, `BuildingService`, `CombatService`, `EconomyService`, `PassiveIncomeService`, `KingService`) ham sabit yerine birleşik efektif değeri okur.

## 10. W4 — Askeri Otomasyon & Kamp Muhafızları (Uygulandı)
- **Kamp Muhafızlığı (`Config.CAMP_GUARD`, geçici değerler):** Oyuncu mevcut askerlerini (Piyade/Okçu) kendi `LumberCamp` veya `MiningCamp` yapılarına muhafız olarak atayabilir (`maks 5 muhafız/kamp`, `24 stud` savunma yarıçapı, `36 stud` takip sınırı). Muhafız kapasitesi işçi kapasitesinden bağımsızdır ve toplam ordu kapasitesini artırmaz.
- **Savunmacı Döngü & Çok Hedefli Moblar:** Muhafızlar `NavigationService` ile kamp çevresindeki ayrı görev noktalarına yürür, savunma alanındaki geçerli mobları (`Slime`, `ForestSlime`, `QuarrySlime`) otomatik hedefler, menzile girip savaşır; hedef ölünce veya `36` stud sınırını aşınca kamp görevine döner (kalıcı muhafızlık niyeti korunur). Moblar köy güvenli alanları dışındaki Kral, asker ve muhafızları hedefleyebilir ve engelleri dikkate alarak yuvalarına döner.
- **Emir Önceliği:** Manuel RTS emirleri (`Move`, `Attack`, `Stop`, `HoldPosition`, `Return`) otomasyonu durdurur ama kamp üyeliğini silmez (`ResumeAuto` ile geri döner). Genel `AttackCamp` komutu varsayılan olarak kamp muhafızlarını korur.

## 11. W5 — Dünya Tehditleri & Savunma Yapıları (Uygulandı)
- **Bölge Yağmacıları (`CampRaiderForest`, `CampRaiderQuarry`):** Açık dünya bölgelerinde (`SharedForest`, `SharedQuarry`) konumlanan `canThreatenCamps = true` düşmanları, aynı bölgedeki fiziksel olarak yerleştirilmiş kamplara yaklaşır (kamp başına maks `2` yağmacı) ve yakında savaşçı (Kral/asker/muhafız) varsa anında savunmacıya döner. Yağmacılar kampları veya binaları yok etmez, işçileri kalıcı öldürmez; keşif ganimeti (`Shards = 0`, `equipDropChance = 0`) standart keşif moblarından ayrı tutulur.
- **Kamp Tehdit Durum Makinesi (`Config.CAMP_THREAT`):** Oyuncunun manuel durdurmasından (`camp.active`) ayrı olarak her kamp merkezi `0.5 sn` taramayla `Safe | Threatened | UnderAttack | Recovering` durumlarını yönetir (`ATTACK_RADIUS = 14`, `THREAT_RADIUS = 26`, `RECOVER_DURATION = 3.0 sn`). `UnderAttack` veya `Recovering` sırasında yeni kaynak toplama durur; işçilerin taşınan yükü (`carryAmount`), `WaitingForDropoff` teslimat koruması, kamp üyeliği ve manuel RTS emirleri bozulmaz. Tehdit kalktığında yalnızca `camp.active == true` kamplar otomatik devam eder.
- **Savunma Yapıları & İlk Kule (`ArcherTower`):** Üretim kamplarından ayrı `DefenseStructure` kaydı olarak yönetilir (`1×1` footprint, maliyet `80 Odun + 60 Taş`, hasar `12`, atış aralığı `1.5 sn`, menzil `24 stud`, maks `2`, kendi kampına maks `42 stud`). Kule savaşı merkezi `CombatService` döngüsünde tekil hedef/ödül atomikliğiyle (yalnızca PvE moblar, sıfır dost ateşi) çalışır; kule başına ayrı `Heartbeat` açılmaz.
- **Erişim Politikası:** Uzun vadeli kilit `unlockRequirements = { minMerge = 2 }` veri olarak tanımlıdır; mevcut prototipte sunucu kontrollü `Config.PROTOTYPE_ACCESS.ALLOW_ARCHER_TOWER = true` bayrağı ile erken test erişimi sağlanır.

## 12. W6 — Kalıcı Oyuncu Profili & Dünya Oturumları (Uygulandı)
- **Veri Ayrımı (Schema v7):** Tek `player_<userId>` DataStore anahtarı içinde mantıksal ayrım:
  - **`PersistentProfile`:** `mergeCount` (başlangıç `0`), `playerLevel` (başlangıç `1`, henüz yeni XP sistemi yok), `rng` (koleksiyon sahipliği, aktif Kale varyantı, ekipmanlar, `shards`), `permanentUnlocks`.
  - **`ActiveCivilization`:** `worldRunId`, `civilizationRunId`, `plotId`, `age`, `resources` (`Wood/Stone/Food/Gold`), `passiveIncome`, `buildings`, `camps`, `defenses`, `civilizationSkills`, `workers`, `combat` (fetih + asker/muhafızlar), `worldBonuses`, `lastSavedAt`, `lastOfflineRewardedAt`, `lastOfflineCivRunId`.
- **Dünya Kimlikleri & Oturum Politikası:** `UserId`, `WorldRunId`, `CivilizationRunId` ve geçici `JobId` ayrıldı (`docs/W6_ARCHITECTURE_AND_POLICY.md`). `JobId` değişimi veya bağlantı kopması medeniyeti sıfırlamaz. Yeni Dünya işlemi açık onay (`ConfirmNewWorldModal`) + benzersiz `transitionId` ile atomik tek `UpdateAsync` üzerinden çalışır, kalıcı profili korur ve **`MergeCount` değerini artırmaz**. Üretimde `Config.WORLD_SESSION.ALLOW_NEW_WORLD_IN_PROD = false` ile varsayılan kapalıdır.
- **M1 Merge Hazırlığı & Erişim Altyapısı:** `BuildingService.CheckUnlockAccess` kalıcı `MergeCount` değerini okuyarak kilit kontrolü yapar (`ALLOW_ARCHER_TOWER` prototip erişimi sunucu kontrollü korunur). `CommitCivilizationTransition` gelecekteki `"Merge"` nedeni için tek atomik geçiş kontratına hazırdır.

## 13. M1 — İlk Merge Oynanış Döngüsü (`Merge 0 → Merge 1`, Uygulandı)
- **Geçiş Güvenliği (W6.3):** `CommitCivilizationTransition` sonucu `Committed | DefinitiveFailure | Unknown` olarak ayrılır. `Unknown` durumunda ekonomi ve tüm oyuncu döngüleri (`UnitService`, `CombatService`, `PassiveIncomeService`, `EconomyService`) kilitli kalır ve `GetAsync` önbelleğini atlayan salt-okunur `UpdateAsync` (`VerifyAuthoritativeRecord`) ile yetkili kayıt doğrulanır. Aynı dünyada yapılan yerel yenilemede `WorldRunId` sabit kalır, yalnızca `CivilizationRunId` yenilenir; offline Food işareti `LoadPlayer` `UpdateAsync` içinde atomik damgalanır.
- **İlk Merge Gereksinimleri (`Config.MERGE_TIERS[1]`, *geçici*):** `MergeCount = 0`, `Çağ 2`, en az `3` fiziksel Ev, `Taxation Lv.1`, en az `1` fiziksel yerleştirilmiş üretim kampı (`pendingPlacement` hariç), `EnemyCamp` fethedilmiş, en az `100 Gold` (yeterlilik koşulu; ayrıca kesilmez). Yalnızca `Merge 0 → 1` etkindir (`Merge 2+` gelecek aşamalarda eklenecektir).
- **Merge 1 Kalıcı İçerik Açılımları (*geçici değerler*):**
  - **`Stable` (Ahır — 2×2 Ana Köy Binası):** `100 Odun + 60 Taş`, maks `1`, `+3` ordu kapasitesi, `MinMerge = 1`.
  - **`Cavalry` (Süvari — Yakın Dövüş):** `MaxHP 140`, `Damage 20`, `AttackInterval 1.5 sn`, `MoveSpeed 16`, maliyet `60 Odun + 60 Gıda`, gerekli bina `Stable`, `MinMerge = 1`. Tüm muhafızlık, otomatik savaş ve RTS emirlerini destekler.
  - **`MiningSpeed` (Madencilik Hızı — `Production` Skill):** Maks Lv.5, seviye başına `+%10` taş toplama hızı (`40 Odun + 20 Taş × lv`, `MinMerge = 1`); yeni medeniyette Lv.0 başlar, yalnızca köy/kamp taş toplamayı hızlandırır.
- **Birleşik Sunucu Erişim Kontrolü:** Köy inşaatı (`Stable`), açık dünya inşaatı (`ArcherTower`), veri odaklı asker eğitimi (`TrainSoldier`) ve yetenek geliştirme (`SkillService`) tek yetkili `MergeCount` kuralını uygular. Normal oynanışta yeni `Archer` ve `ArcherTower` `Merge 2` kilidine bağlıdır (`ALLOW_ARCHER_TOWER = false`); eski kayıtlardaki mevcut okçu ve kuleler silinmez. Üretimde `ALLOW_NEW_WORLD_IN_PROD = false` ve `ALLOW_MERGE_IN_PROD = false` korunur.

## 14. G5 — Genişletilmiş RNG & Koleksiyon Sistemi (G5.0, G5.1, G5.2 Uygulandı)
- **Birleşik Veri Odaklı Katalog (`ContentCatalog.luau`):** Tüm RNG içerikleri (`KeepVariant`, `King`, `WorkerVariant`, `Weapon`, `Armor`) tek katalogda tanımlanır. Nadirlik kademeleri (`Common`, `Uncommon`, `Rare`, `Epic`, `Legendary`, `Mythic`, `Secret`), renk kodları ve saf yardımcı fonksiyonlar (`GetContentDef`, `GetRarityDef`, `ComputeTableOdds`, `PickWeightedEntry`) paylaşımlı modülden okunur. Mevcut `KeepVariantBanner` (`60/25/15`) ve `EquipmentBanner` (`30/30/15/15/5/5`) ağırlıkları ile eski kayıt kimlikleri birebir korunur; bilinmeyen/devre dışı koleksiyon kimlikleri yükleme/kaydetmede silinmez.
- **RNG Güvenliği (G5.0):** `RNGService.RollTable` kaynak kesmeden önce `ValidateTableDef` ile tablo bütünlüğünü (boş tablo, bilinmeyen/yanlış kategori içerik, `<=0`/`NaN`/`Inf` ağırlık, geçersiz para birimi, `LootOnly`, `enabled=false`) doğrular. `requestId` (`1..64` karakter) zorunludur ve `tableId:civGen:requestId` ile tekilleştirilir; geçiş (`Transitioning`/`Unknown`) veya kilitli oturumda tüm RNG işlemleri reddedilir. `UnlockWithShards` tüm katalog kategorilerinde çalışır. `MergeService.RequestMerge` için `expectedSourceCivId` zorunlu hale getirilmiştir.
- **Kral Koleksiyonu (G5.1 — `KingBanner`, *geçici oranlar ve bonuslar*):** Maliyet `40 Odun + 25 Taş`, tekrar `+10 Parça`.
  - `VillageKing` (Common `%50`, başlangıç ücretsiz): Standart Kral.
  - `ForestKing` (Uncommon `%28`, `40 Parça`): `+%10` Odun toplama hızı.
  - `MinerKing` (Rare `%15`, `80 Parça`): `+%15` Maden (Taş) toplama hızı.
  - `MerchantKing` (Epic `%3`, `140 Parça`): Vergi Sistemi açıkken `+%15` pasif Altın geliri.
  - `WarKing` (Epic `%3`, `140 Parça`): `+%15` NPC asker hasarı.
  - `RoyalKing` (Legendary `%1`, `240 Parça`): `+%10` tüm toplama hızı ve `+%10` asker hasarı.
  - **Güvenlik Kuralları:** Kral değişimi yalnızca güvenli köy alanında (`IsKingInSafeVillage`) yapılır, mevcut silah/zırh kuşanımını korur, hasarlı Kralı asla iyileştirmez (`hp = min(hp, maxHp)`), `MerchantKing` değişiminden hemen önce `PassiveIncomeService.FlushNow` ile geriye dönük Altın sıçramasını engeller ve `CombatService.RefreshSoldierStats` yaşayan askerleri istiflemeden günceller.
- **İşçi Koleksiyonu (G5.2 — `WorkerBanner`, *geçici oranlar, maliyetler ve bonuslar*):** Maliyet `35 Odun + 20 Taş`, tekrar `+10 Parça`. İşçi varyantı açmak **ücretsiz NPC üretmez**; oyuncu açtığı varyantı mevcut nüfus kapasitesi (`popCap`) ve veri odaklı `recruitCost` ile `İşçiler` panelinden yetiştirir.
  - `StandardWorker` (Common `%50`, başlangıç ücretsiz, yetiştirme `20 Gıda`): Standart işçi.
  - `SwiftLumberjack` (Uncommon `%28`, `40 Parça`, yetiştirme `15 Odun + 25 Gıda`): Yalnızca odunda `+%15` toplama hızı.
  - `StrongCarrier` (Rare `%15`, `75 Parça`, yetiştirme `20 Odun + 10 Taş + 30 Gıda`): `+2` taşıma kapasitesi.
  - `ExpertMiner` (Epic `%6`, `120 Parça`, yetiştirme `25 Odun + 20 Taş + 35 Gıda`): Yalnızca taşta `+%35` toplama hızı (odunda `+0`).
  - `MasterWorker` (Legendary `%1`, `200 Parça`, yetiştirme `40 Odun + 30 Taş + 45 Gıda`): `+%20` tüm toplama hızı ve `+2` taşıma kapasitesi.
  - **Birleştirme & İzolasyon:** `gatherTime = max(floor, base / (1 + Skill + King + WorkerVariant))` (toplamsal ve üst sınırlı `[0, 2.5]`; fiziksel tabanlar: Odun `0.6 sn`, Taş `0.8 sn`, Gıda `0.8 sn`). Her işçi yalnızca kendi `workerVariantId` bonusunu alır; `CampAdjustWorker` eşleşen boşta uzmanı önceliklendirir (manuel RTS emirlerini bozmaz). Merge ve Yeni Dünya sonrasında kalıcı koleksiyon ve `activeKing` korunur; aktif medeniyet işçileri başlangıç `StandardWorker` olarak sıfırlanır ve açılmış özel işçiler yeni medeniyette yeniden yetiştirilebilir.
- **Bağımsız Arayüz (`CollectionUI.luau` + `WorkerPanel`):** 4 gerçek sekme (`Krallar`, `Ana Bina`, `İşçiler`, `Ekipman`), `ComputeTableOdds` kaynaklı şeffaf oranlar, `RollTable` GUID isteği, Parça ile açma ve kuşanma; `WorkerPanel` içinde sahip olunan işçi varyantı seçici ve satır etiketleri.

## 15. G5.3 & G5.4 Mimari Hazırlık Notları (Henüz Uygulanmadı)
- **G5.3 — Asker Varyantları (`SoldierVariant`):**
  - `ContentCatalog.SOLDIER_VARIANTS` altında `baseType` (`Infantry`, `Cavalry`, `Archer`), `variantId`, `rarity`, `modifiers` (`maxHpBonus`, `damageBonus`, `attackSpeedBonus`, `moveSpeedBonus`), `trainCost`, `unlockRequirements` (ör. `Cavalry` varyantları için `minMerge = 1` + `Stable`, `Archer` için `minMerge = 2`) ve `visualRef` tanımlanmalıdır.
  - `CombatService` `SoldierRecord` yapısına `soldierVariantId` eklenmeli; `TrainSoldier(player, soldierType, variantId?)` ile sahiplik + `MergeCount` + bina + ordu kapasitesi doğrulanmalı; `ModifierService.GetSoldierStats(player, soldierType, variantId)` tek noktadan `Skill + King + SoldierVariant` hesabını yapmalıdır.
  - `PlayerStateService` `combat.soldiers[i].soldierVariantId` alanını Schema v7 içinde geriye uyumlu saklamalıdır (eksik alan varsayılan standart asker varyantına düşer). `CollectionUI` yalnızca G5.3 uygulandığında `Askerler` sekmesini açmalıdır.
- **G5.4 — Bina Varyantları (`BuildingVariant`):**
  - `ContentCatalog.BUILDING_VARIANTS` altında `baseType` (`House`, `Barracks`, `Stable`, `LumberCamp`, `MiningCamp`, `ArcherTower`), `variantId`, `rarity`, `modifiers` (`populationBonus`, `passiveGoldBonus`, `campRadiusBonus`, `towerDamageBonus`), `unlockRequirements` ve `visualRef` tanımlanmalıdır.
  - `BuildingRecord`, `CampRecord`, `DefenseRecord` üzerine isteğe bağlı `variantId` alanı eklenmeli; görsel/kaplama seçimi ile oynanış modifier'ı `PassiveIncomeService` (`FlushNow` önce!) ve `BuildingService.GetPopulationCapacity` üzerinden okunmalıdır. Mevcut kayıtlı binalar varsayılan standart varyantı korur.

## 16. Onaylanan Geliştirme Sıralaması (G5.2 Sonrası)
1. ~~**P1.1..P2.1, W4..W6.3, M1 & G5 (G5.0, G5.1, G5.2):**~~ Tamamlandı ve Studio'da doğrulandı.
2. **G5.3 (`SoldierVariant`) & G5.4 (`BuildingVariant`) veya Ekonomi/Denge Geçişi** *(kullanıcı onayıyla başlatılacak)*.
3. **Merge 2 (`ArcheryRange`, `Archer`, `ArcherTower` tam akışı) & Yayımlanmış Çok Sunuculu Teleport Doğrulaması.**
