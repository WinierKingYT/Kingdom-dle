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

## 15. G5.2.1, G5.3 (Asker Varyantları) & G5.4 (Bina Varyantları) (Uygulandı)
- **RNG İşlem Güvenliği (G5.2.1):** `RNGService.RollTable` harcama sonrası herhangi bir hata veya seçim başarısızlığında hem kaynakları hem `shards`/`collection` durumunu tam geri alır (transactional rollback). Tüm RNG ve `UnlockWithShards` Remote çağrıları kaynak `CivilizationRunId` + zorunlu `requestId` (`1..64` karakter) doğrular; eski medeniyetten gelen gecikmiş istekler reddedilir ve istemci asla RNG fonksiyonu/sonucu/maliyeti belirleyemez. Kilitli tablo/içerik politikası: tablo `minMerge` kilitliyse tüm roll reddedilir; açık tablo içindeki kilitli veya devre dışı girdiler hem `ComputeTableOdds(tableId, { mergeCount })` hem `PickWeightedEntry` havuzundan elenerek gösterilen oranların gerçek seçilebilir havuzla birebir eşleşmesi sağlanır.
- **Asker Varyant Koleksiyonu (G5.3 — `SoldierVariant`, *geçici değerler*):** Temel sınıf (`UnitType`: `Infantry`, `Cavalry`, `Archer`) ile `SoldierVariantId` ayrıldı; varyant temel sınıfın Merge veya bina kuralını geçersiz kılamaz ve roll sonucu ücretsiz asker doğurmaz.
  - **`InfantryBanner` (`40 Odun + 30 Taş`, tekrar `+10 Parça`, `BaseType = Infantry`):** `StandardInfantry` (Common `%50`, `1.00x`, ücretsiz başlangıç), `ShieldGuard` (Uncommon `%28`, `+%20 HP`, `1.15x`), `Berserker` (Rare `%15`, `+%25 Hasar, -%10 HP`, `1.25x`), `EliteInfantry` (Epic `%6`, `+%20 HP, +%20 Hasar`, `1.50x`), `RoyalKnight` (Legendary `%1`, `+%30 HP, +%25 Hasar`, `1.75x`).
  - **`CavalryBanner` (`60 Odun + 40 Taş`, tekrar `+10 Parça`, `BaseType = Cavalry`, `MinMerge = 1`):** `StandardCavalry` (Common `%50`, `1.00x`, koleksiyonda ücretsiz; eğitim için Merge 1 + Ahır zorunlu), `ScoutCavalry` (Uncommon `%28`, `+%20 Hız`, `1.15x`), `HeavyCavalry` (Rare `%15`, `+%30 HP, -%10 Hız`, `1.25x`), `AssaultCavalry` (Epic `%6`, `+%30 Hasar`, `1.50x`), `RoyalCavalry` (Legendary `%1`, `+%25 HP, +%20 Hasar, +%10 Hız`, `1.75x`). Merge 0 oyuncusu `CavalryBanner` kullanamaz.
  - **Modifier & Maliyet Formülleri (`ModifierService`):**
    - `EffectiveDamage = max(1, round(BaseDamage × clamp(1 + KingDamageBonus + VariantDamageBonus, 0.5, 3.0)))`
    - `EffectiveMaxHP = max(10, round(BaseMaxHP × clamp(1 + VariantHealthBonus, 0.5, 3.0)))`
    - `EffectiveMoveSpeed = max(6, round(BaseMoveSpeed × clamp(1 + VariantMoveSpeedBonus, 0.5, 2.5) × 10) / 10)`
    - **Eğitim Maliyeti Sırası:** `EffectiveCost = max(1, round(BaseCost × KeepSoldierCostMult × VariantTrainingCostMultiplier))`.
    - `CombatService.RefreshSoldierStats` Kral değişiminde varyant bonusunu korur, istiflemez ve asla iyileştirmez (`hp = min(hp, maxHp)`). Asker ölümü kalıcı koleksiyonu silmez; eski kayıtlı `Archer` birimleri korunur.
- **Bina Varyant Koleksiyonu (G5.4 — `BuildingVariant`, *geçici değerler*):** Varyant yeni bina türü değildir; tüm Ev varyantları ortak `HouseCapacity` sınırını paylaşır. Roll sonucu ücretsiz bina oluşturmaz.
  - **`HouseBanner` (`40 Odun + 30 Taş`, tekrar `+10 Parça`, `BaseType = House`):** `StandardHouse` (`%50`, `1.00x`), `FamilyHouse` (`%28`, `+1 Nüfus`, `1.15x`), `MerchantHouse` (`%15`, `+%25 Pasif Altın`, `1.25x`), `NobleHouse` (`%6`, `+2 Nüfus, +%15 Pasif Altın`, `1.50x`), `RoyalHouse` (`%1`, `+3 Nüfus, +%30 Pasif Altın`, `1.75x`). Nüfus bonusu seviyeden bağımsız **bir kez** eklenir; pasif Altın bonusu yalnızca o evin gelirini etkiler.
  - **`LumberCampBanner` & `MiningCampBanner` (`50 Odun + 30 Taş`, tekrar `+10 Parça`):** `Standard*Camp` (`%65`, `1.00x`), `Expanded*Camp` (`%25`, yalnızca o kampta `+1` işçi kapasitesi, `1.25x`), `Master*Camp` (`%10`, yalnızca o kampa bağlı otomatik işçilere `+%15` eşleşen kaynak toplama hızı, `1.50x`).
  - **Birleştirme Formülleri:**
    - `BuildingGoldRate = BaseLevelGoldRate × (1 + BuildingVariantGoldBonus)` · `TotalGoldRate = Sum(BuildingGoldRate) × (1 + TaxEfficiencyBonus + KingGoldBonus)` (`Taxation` zorunlu, offline Gold kapalı).
    - `GatherSpeedBonus = clamp(Skill + King + WorkerVariant + ActiveCampVariantBonus, 0, 2.5)` (yalnızca ilgili kampa `autoEnabled = true` bağlı işçilere; manuel RTS ile ayrılanlar ve başka kamplar almaz).
  - **Yükseltme & Kalıcılık:** `TryUpgradeBuilding` varyantı, bina kimliğini ve sayısını korur; `pendingPlacement` kamplar `buildingVariantId` kaybetmez; Merge sonrası koleksiyon korunur, fiziksel yapılar tek `StandardHouse` olarak sıfırlanır.
- **Shard Ekonomisi Denge Notu (Bölüm 22):** En ucuz banner (`KeepVariantBanner`: `30W + 15S` veya `EquipmentBanner`: `25W + 20S` → tekrar `+10 Shard`) ile `RoyalCavalry` (`260 Shard`) açmak `26` tekrarlı roll (`~650–780W + 390–520S`) gerektirir; mevcut prototipte `Cavalry` zaten `Merge 1` kilidi altındadır ancak erken oyunda ucuz banner'dan Shard biriktirip yüksek maliyetli `RoyalKing`/`RoyalHouse` (`240 Shard`) açma hızı sonraki denge geçişinde tekrar değerlendirilecektir.

## 16. M2 — Ranged Warfare & Merge Progression (M2.0, M2.1, M2.2 — Uygulandı)
- **Çok Seviyeli Merge İlerlemesi (M2.0 — `Config.MERGE_TIERS[2]`, *geçici gereksinimler*):**
  - **Gereksinimler (`Merge 1 → 2`):** Mevcut `MergeCount = 1`, `Çağ >= 2`, en az `5` fiziksel Ev (tüm Ev varyantları sayılır), en az `1` fiziksel `LumberCamp` ve `1` fiziksel `MiningCamp` (`pendingPlacement` hariç), en az `1` `Stable`, en az `1` yaşayan `Cavalry` (tüm Süvari varyantları sayılır), `MiningSpeed Lv >= 2`, `Taxation Lv >= 1`, `EnemyCamp` fethedilmiş, `Gold >= 250` (yeterlilik koşulu, ayrıca harcanmaz). Hiçbir gereksinim nadir RNG içeriği zorunlu kılmaz.
  - **Kalıcı Açılımlar:** `Archer`, `ArcheryRange`, `ArcherTower`, `ArcherBanner`, `ArcherTowerBanner`, `ArcheryDamage`, `TowerEngineering`. Medeniyet yetenek seviyeleri sıfırlanmaya devam eder; `Merge 3` henüz aktif değildir (`maxTierReached = true`).
  - **Atomik Geçiş Güvenliği:** Mevcut `WorldSessionService` / `PlayerStateService` motoru (`expectedSourceCivId`, `expectedMergeCount`, geçiş kilidi altında yeniden değerlendirme, `Unknown` kurtarma) + son 12 işlenmiş `transitionId` kalıcılığı (`recentTransitionIds`) ile eski Merge 1 kimliği Merge 2'de kullanılamaz. `MergePanel` ve `ConfirmMergeModal` tamamen veri odaklıdır.
- **Okçu Eğitim Merkezi, Menzilli Savaş & Gerçek Kule Erişimi (M2.1):**
  - **`ArcheryRange` (`Okçu Eğitim Merkezi`, *geçici*):** `MinMerge = 2`, `120 Odun + 80 Taş`, `2×2` ana köy footprint, `maxCount = 1`, `+4` ordu kapasitesi. `Archer.requiredBuilding = "ArcheryRange"` olarak güncellendi; eski kayıtlı `Archer` birimleri silinmez.
  - **Menzilli Savaş & Görüş Hattı (`CombatService.HasRangedLineOfSight`):** Okçular menzilinde durarak ateş eder (gereksiz yakınlaşmaz), hedef menzilden çıkarsa takip eder, kamp muhafızlığında genişletilmiş menzili (`math.max(guardRadius, s.range)`) kullanır ve kozmetik ok ışını (`onTowerShotCallback`, sıfır fizik) ateşler.
  - **Açık Görüş Hattı (LoS) Kuralı:** Sınırlı `workspace:Raycast` (`RespectCanCollide = true`) kullanılır. **Engelleyenler:** katı köy binaları (`Keep`, `House`, `Barracks`, `Stable`, `ArcheryRange`), katı açık dünya kampları (`World/Camps`), savunma kuleleri (`World/Defenses`) ve katı fiziksel engeller (`Transparency < 0.85`, tepe `Y > 1.0`). **Engellemeyenler:** dost/düşman NPC'ler (`Soldiers`, `Workers`, `Kings`, `Mobs`), oyuncu karakterleri, hedefin kendisi, zemin ve doğal kaynak serpintileri (`SharedResources`, `Plots/*/Resources`).
  - **`ArcherTower` Gerçek Erişimi:** `MergeCount >= 2` olan oyuncu prototip bypass olmadan (`ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`) doğrudan `ArcherTower` inşa edebilir.
- **Okçu & Kule RNG Varyantları ve Military Skill Tree (M2.2 — *geçici değerler*):**
  - **`ArcherBanner` (`60 Odun + 40 Taş`, tekrar `+10 Parça`, `MinMerge = 2`, `BaseType = Archer`):** `StandardArcher` (`%50`, `1.00x`, RNG gerektirmeden ücretsiz), `SwiftArcher` (`%28`, `+%20 Saldırı Hızı`, `1.15x`), `LongbowArcher` (`%15`, `+%25 Menzil`, `1.25x`), `Sharpshooter` (`%6`, `+%30 Hasar, -%10 Saldırı Hızı`, `1.50x`), `RoyalArcher` (`%1`, `+%20 Hasar, +%20 Menzil`, `1.75x`).
  - **`ArcherTowerBanner` (`70 Odun + 50 Taş`, tekrar `+10 Parça`, `MinMerge = 2`, `BaseType = ArcherTower`):** `StandardArcherTower` (`%50`, `1.00x`, ücretsiz başlangıç), `WatchTower` (`%28`, `+%20 Menzil`, `1.15x`), `RapidFireTower` (`%15`, `+%20 Saldırı Hızı`, `1.25x`), `HeavyArcherTower` (`%6`, `+%30 Hasar`, `1.50x`), `RoyalArcherTower` (`%1`, `+%20 Hasar, +%20 Menzil`, `1.75x`). Tüm kule varyantları ortak `ArcherTower` bina sınırını (`maxCount = 2`) paylaşır; roll ücretsiz kule doğurmaz.
  - **Saldırı Aralığı & Birleşik Modifier Formülleri (`ModifierService`):**
    - `EffectiveAttackInterval = max(0.25, BaseAttackInterval / clamp(1 + AttackSpeedBonus, 0.5, 3.0))` (negatif hız saldırı aralığını temiz artırır).
    - `EffectiveRange = max(4, round1(BaseRange × clamp(1 + RangeBonus, 0.5, 2.5)))`.
    - `ArcherDamage = max(1, round(BaseDamage × clamp(1 + KingDamageBonus + ArcheryDamageSkill + VariantDamageBonus, 0.5, 4.0)))` (tek kaynak, istiflenmez).
    - `TowerDamage = max(1, round(BaseTowerDamage × clamp(1 + TowerEngineeringSkill + VariantDamageBonus, 0.5, 4.0)))` (kule başına izole `buildingVariantId`).
  - **Military Skill Tree (`MinMerge = 2`, `maxLevel = 5`):**
    - `ArcheryDamage` (`Okçuluk`): `+%10 Okçu Hasarı / seviye`, taban maliyet `60 Odun + 40 Gıda + 50 Altın` (yalnızca Okçu).
    - `TowerEngineering` (`Kule Mühendisliği`): `+%10 Kule Hasarı / seviye`, taban maliyet `50 Odun + 50 Taş + 75 Altın` (yalnızca savunma kuleleri).
    - Yetenek alımında yaşayan okçular `CombatService.RefreshSoldierStats` ile iyileştirme/istifleme olmadan anında güncellenir.

## 17. M3 — Magic Warfare & Merge 3 (M3.0, M3.1, M3.2 — Uygulandı, Studio Play Doğrulaması Backlog'da)
- **Merge 3 İlerlemesi (M3.0 — `Config.MERGE_TIERS[3]`, *geçici gereksinimler*):** `MergeCount = 2`, Çağ `>= 2`, `8` fiziksel Ev, `1` fiziksel `LumberCamp` + `1` `MiningCamp`, `1` `Stable`, `1` `ArcheryRange`, `1` fiziksel `ArcherTower` (`pendingPlacement` hariç; tüm varyantlar sayılır), `2` yaşayan `Archer`, `ArcheryDamage Lv >= 2`, `TowerEngineering Lv >= 2`, `EnemyCamp` fethi, `Gold >= 500` (yeterlilik koşulu). Kalıcı açılımlar: `Mage`, `MageAcademy`, `MageTower`, `MageBanner`, `MageTowerBanner`, `MagicMastery`, `ArcaneEngineering`. `Merge 4` kapalıdır.
- **`MageAcademy` & `Mage` (M3.1, *geçici*):** `MageAcademy` (`2×2`, `180W+120S+100G`, `maxCount=1`, `+3` ordu, `MinMerge=3`). `Mage`: `55 HP`, `16` hasar, `20 stud` menzil, `8` hız, `2.0 sn` aralık (`8.0` tek hedef DPS), `7 stud` alan yarıçapı, `maxTargets = 4`, `0.60x` ikincil hasar (`23.0` 4-hedef DPS), maliyet `40W+40F+30G`, `MageAcademy` zorunlu.
- **Ortak Alan Hasarı (`CombatService.ApplyAreaDamage`) & M2 Savaş Düzeltmeleri (M3.1):**
  - Hem `Mage` hem `MageTower` tarafından paylaşılan sunucu otoriteli AoE: ana hedef tam hasar, yarıçap içi engelsiz PvE moblar `0.60x` hasar (ana hedef dahil `<= maxTargets`, eşit mesafede deterministik `id` sırası, aynı hedefe çift hasar yok, `NaN`/`Inf`/negatif reddi, katı engel arkasındaki hedefler dışlanır, tekil ölüm ödülü).
  - **M2 Düzeltmeleri:** Menzil dışından hasar alan mob hareketli saldırgana (`Soldier`/`King`) `leashRange` ve güvenli köy sınırları içinde karşılık verir (`provokedChase`); sabit kuleler ayrı tutulur (kamp/kule yıkımı yok). Kule LoS'u kendi modelini dışlayarak parapet yüksekliğinden (`7.2`) raycast yapar. Geçersiz/ayrılmış oyuncu oturumlarının kuleleri hasar/ödül üretmez (`CombatService.SetSessionValidator`).
- **`MageTower` & M3.2 RNG / Military Skill Tree (*geçici*):**
  - `MageTower`: `1×1`, `150W+120S+80G`, `18` hasar, `22` menzil, `2.5 sn` (`7.2` tek hedef / `20.4` 4-hedef DPS), `6` alan yarıçapı, `maxTargets = 4`, `0.60x`, `maxCount = 2` (`ArcherTower`'dan ayrı kapasite; toplam savunma yoğunluğu ileride küresel sınır için not edildi), `SharedForest`/`SharedQuarry`.
  - **`MageBanner` (`80W+50S+30G`, `+10` Shard) & `MageTowerBanner` (`90W+70S+40G`, `+10` Shard, `MinMerge = 3`):** `Standard*` (`%50`, `1.00x`, RNG'siz), `Fire*` (`%28`, `+%25` alan, `1.15x`), `Frost*` (`%15`, `+%20` menzil, `1.25x`), `Lightning*` (`%6`, `+%25` saldırı hızı, `1.50x`), `Royal*` (`%1`, `+%20` hasar + `+%25` alan, `1.75x`). Yeni yakma/dondurma/zincirleme efekt motoru yoktur.
  - **Military Skill Tree (`MinMerge = 3`, `maxLevel = 5`):** `MagicMastery` (`+%10 MageDamage/lv`, `60W+60F+100G`, yalnızca Büyücü) ve `ArcaneEngineering` (`+%10 MageTowerDamage/lv`, `60W+80S+100G`, yalnızca `MageTower`; genel `TowerEngineering` ile toplamsal).

## 18. G6 — Active King Gameplay, Dungeon & Battle Tower (G6.0–G6.3 — Uygulandı, Studio Play Backlog'da)
- **Kral Savaş Yetenekleri (`Config.KING_ABILITIES`, *geçici*, sunucu otoritesi):**
  - `BasicAttack` (`1.0x`, aktif silah hasarı & saldırı aralığı), `HeavyAttack` (`1.8x`, `6 sn` CD, tek hedef), `Dash` (`8 stud`, `5 sn` CD, katı engel/sınır kontrolü, hasar bağışıklığı yok), `AreaStrike` (`1.0x` ana / `0.60x` ikincil, `6 stud` yarıçap, maks `4` hedef, `10 sn` CD, M3 `ApplyAreaDamage` / `SelectAreaSecondaryTargets` altyapısını yeniden kullanır), `Guard` (`%50` hasar azaltma, `3 sn`, `15 sn` CD, istiflenemez).
  - Kral/ekipman değişimi veya XP seviye atlaması asla ücretsiz iyileştirme yapmaz ve cooldown sıfırlamaz. Güvenli köyde sınırlı veri odaklı iyileşme (`5 HP/sn`, Encounter dışında) tanımlıdır.
- **Kalıcı XP & Oyuncu Seviyesi (`Config.PLAYER_LEVEL`, *geçici*):** Level `1..50`, gereksinim `100 + 50 × (mevcut seviye - 1)` XP, kazanılan her seviye `+%0.5` temel kral hasarı ve maksimum can (kümülatif üst sınır `%25`). Yalnızca aktif kral öldürmesi (`WORLD_KING_KILL_XP = 15`), Dungeon ve Savaş Kulesi XP üretir; asker/kule öldürmeleri XP üretmez. Merge/NewWorld ile sıfırlanmaz.
- **Savaş Bağlamı & Ortak Encounter Sistemi (`EncounterCatalog`, `EncounterService`):** `World` vs `Encounter` ayrımı; `4` sınırlı izole arena slotu (`X = 480 + (slot-1)*120`, `44×44` iç alan, katı duvarlar — açık dünya `[-180, 180]` genişletilmedi). Durumlar: `Preparing`, `Active`, `StageCleared`, `Completed`, `Failed`, `Cancelled`, `RewardPending`, `Rewarded`. Encounter sırasında açık dünya toplaması/saldırısı engellenir, medeniyet üretimi ve kamp savunmaları normal çalışmaya devam eder; aktif karşılaşma sırasında Merge/NewWorld reddedilir.
- **İlk Dungeon (`BanditHideout`, *geçici*):** Çağ `>= 2`, Merge yok. Aşama 1 (`3 Bandit`), Aşama 2 (`3 Bandit + 1 EliteBandit`), Aşama 3 (`1 BanditLeader`). Tamamlama: `60W, 40S, 30F, 25G, 15 Shard, 100 XP`, `%25` `EquipmentBanner`, `120 sn` kalıcı cooldown.
- **Ortak Boss Yetenekleri (`EncounterCatalog.BOSS_ABILITIES`, *geçici*):** `GroundSlam` (`1 sn` görsel uyarı, `6 stud`, `18` hasar, `8 sn` CD, darbe anında gerçek kral konumu doğrulanır — kaçınılabilir) ve `Enrage50` (`%50` HP altında tek seferlik `1.25x` hasar ve `+%15` saldırı hızı).
- **Savaş Kulesi (`BattleTower`, 5 Kat, *geçici*):** Merge `>= 1`, Çağ `>= 2`. Kat 1 (`2 Bandit`), Kat 2 (`3 Bandit`), Kat 3 (`2 Bandit + 1 EliteBandit`), Kat 4 (`2 EliteBandit`), Kat 5 (`TowerGuardian` `320 HP / 14 Hasar / 2.2 sn`). Katlar arası otomatik can dolumu yok; her kattan sonra `Sonraki Kat` veya `Güvenli Çıkış`. Kat bazlı kaynak + XP (tekrarda `%50`), Kat 5 kalıcı ilk tamamlama (`+40 Shard` + garantili ekipman; tekrarda `+5 Shard` + `%15` ekipman), `highestTowerFloor` kalıcı kaydı.

## 19. G6.4 & G7 — Ödül Güvenliği, Çağ 3 (Demir Çağı), Ticaret Merkezi & Üretim Zinciri (Uygulandı, Studio Play Backlog'da)
- **G6.4 Encounter Ödül Güvenliği & Üretim Kapısı:** `Config.WORLD_SESSION.ALLOW_ENCOUNTERS_IN_PROD = false` eklendi (`EncounterService.IsEncountersAllowed`). `defaultGrantStageReward` ve `defaultGrantCompletionReward` işlem öncesi tam doğrulama, `rewardId` başına deterministik ön-çekilişli ganimet önbelleği (`RNGService.PreviewMobLoot` / `ApplyPreRolledLoot`), kısmi hatada tam bellek geri alması ve `SavePlayer` + `VerifyAuthoritativeRecord` doğrulaması uygular (belirsiz kayıtta `"RewardPending"` raporlanır). Kule kat ödülü kazanıldığında ölüm, erken çıkış veya bağlantı kopması yollarının tamamında `120 sn` cooldown uygulanır.
- **G7.0 Veri Odaklı Çağ & Kaynak Altyapısı:** `Config.RESOURCES` (`Wood`, `Stone`, `Food`, `Gold`, `IronOre`, `Iron`) ve genel `EconomyService` cüzdan/atomik harcama; `MinAge` + `MinMerge` birleşik erişim kontrolleri (`BuildingService`, `SkillService`, `RNGService`, `ResourceService`); `PlayerStateService.EvaluateNextAge` ve `expectedCurrentAge` + `expectedSourceCivId` korumalı `TryAdvanceAge`. Merge ve Age birbirinden bağımsızdır; Merge/NewWorld `Age = 1`, `IronOre = 0`, `Iron = 0`, `productionJobs = {}` olarak sıfırlar.
- **G7.1 Ticaret Merkezi (`Market`, *geçici*):** Çağ 2, Merge 0, `100W + 60S`, `2×2`, `maxCount = 1`. `TradeService` 10'lu sabit paket alım/satım (`Wood 4/8G`, `Stone 5/10G`, `Food 3/6G`, Çağ 3: `IronOre 8/16G`, `Iron 20/40G`; maks `20` paket/işlem, zorunlu `requestId` + `civilizationRunId` dedup; `buy = 2× sell` ile sıfır sonsuz Altın arbitrajı).
- **G7.2 Demir Çağı (`Age 3`), `IronMine` & `ProductionService` (*geçici*):**
  - `Config.AGES[3]`: Çağ 2, `3` Ev, `1` Market, `1` fiziksel `MiningCamp`, `WorkerCarryCapacity Lv.2`, `Taxation Lv.1`, maliyet `250W+200S+150F+150G` (Merge/RNG/Demir şartı yok; Çağ 4 kapalı).
  - `IronMine` (`[-72, 72] × [-168, -114]`, `6` `IronVein` düğümü, `40` kapasite, `5 sn` toplama, `90–150 sn` yenilenme, `MinAge = 3`). `IronMiningCamp` (`100W+80S+40G`, `maxCount=1`, `3` işçi, `30 stud`). Madencilik bonusları (`MiningSpeed`, `ExpertMiner`, `MinerKing`, `IronExtraction`) `IronOre`'a uygulanır; odunculuk bonusları uygulanmaz.
  - `IronSmelter` (`120W+100S+50G`, `2×2`, `maxCount=2`) + `RecipeCatalog` (`SmeltIron`: `3 IronOre + 2 Wood → 1 Iron`, `10 sn`, `AutoRepeat = true`) + merkezi `ProductionService` (`0.5 sn` döngü, tek girdi tüketimi, tek çıktı, duraklatma/devam/reload kalıcılığı, offline işlenmiş üretim kapalı, eski medeniyet callback reddi).
- **G7.3 Çağ 3 Teknolojileri (*geçici*):** `IronExtraction` (`+%10/lv`, maks 5, `60W+40S+30G`), `SmeltingEfficiency` (`+%10/lv`, maks 5, `50S+5I+40G`, min süre `2.0 sn`, maks bonus `+%200`), `SmelterCapacity` (`2→3→4`, maks 2, `100W+100S+10I`).

## 20. G8 — Shared World, Territory Conquest & Social PvP (G8.0–G8.3 — Uygulandı, Studio Play Backlog'da)
- **G8.0 `ProductionService` Teslimat Güvenliği & Sosyal Etkileşim (*geçici değerler*):**
  - `ProductionService.stepPlayerJobs`: `EconomyService.AddResources` doğrulanmadan üretim tamamlanmaz; başarısızlıkta `OutputPending` durumuna geçilir, girdiler yeniden tüketilmez, yeni döngü başlamaz, `pendingOutputs` kayıt/yeniden yüklemede korunur, `jobId` tekilleştirmesiyle mükerrer teslim engellenir ve eski `CivilizationRunId`/`civGen` işleri yeni medeniyete çıktı veremez (offline işlenmiş üretim kapalı).
  - `SocialService`: Roblox `UserId`/`DisplayName` üzerinden aktif sunucu oyuncu listesi, 10 ayrı karşılaştırma kategorisi (`mergeCount`, `age`, `playerLevel`, `collectionRate`, `buildingCount`, `soldierCount`, `passiveGoldPerMin`, `highestTowerFloor`, `controlledTerritories`, `duelWins` — keyfi `PowerScore` yok) ve kilitli/devre dışı öğeleri hariç tutan açık `ContentCatalog.ComputeCollectionCompletion` oranı. 30 sn süreli, 5 sn anti-spam bekleme süreli, `CivilizationRunId` bağlı ve atomik tek-kabul korumalı düello davet akışı.
- **G8.1 Stratejik Bölge Fetihleri (`TerritoryService`, *geçici değerler*):**
  - 4 çakışmasız karakol (`[-180, 180]` köşeleri): `ForestOutpost` (`-138, -114`, `+%10` NPC odun toplama), `MiningOutpost` (`138, -114`, `+%10` taş + demir cevheri toplama), `TradeOutpost` (`-138, 114`, `+%10` vergili pasif Altın), `MilitaryOutpost` (`138, 114`, `+%10` açık dünya NPC asker hasarı; Zindan/Düello arenalarında hariç).
  - `CaptureRadius = 18`, `CaptureDuration = 20 sn` (sabit hız), `min 2` yaşayan asker, oyuncu başı maks `2` bölge, PvE `TerritoryGuard` temizlenmeden fetih başlamaz, `Contested` ilerlemeyi durdurur, ayrılınca ilerleme `0`'a sıfırlanır, açık dünya PvP hasarı kapalıdır.
  - Sahiplik devamı için en az `1` atanmış bölge muhafızı gerekir (kamp muhafızlığı ile karşılıklı dışlama); `0` muhafızda `30 sn` terk edilme sayacı sonunda bölge tarafsızlaşır, bonus kalkar ve PvE muhafızları yeniden doğar. Sahiplik değişiminden önce `PassiveIncomeService.FlushNow` ve ardından `CombatService.RefreshSoldierStats` çalışır. Sahiplik çalışma zamanı (`WorldRunId`/`CivilizationRunId`) verisidir; Merge/NewWorld/SessionLost/ayrılma sonrası temizlenir ve `ResourceService` ortak kaynak erişimini asla engellemez.
- **G8.2 Karşılıklı Onaylı, Kayıpsız Ordu Düelloları (`DuelService`, *geçici değerler*):**
  - `ALLOW_PVP_IN_PROD = false`; açık dünyada PvP tamamen kapalıdır. Yalnızca `SocialService` karşılıklı kabulüyle `Z = 200` üzerinde `4` izole düello arenasında (`X = 480 + (slot-1)*120`) başlar; aynı anda ikinci arena/Encounter/Merge/NewWorld engellenir.
  - Oyuncu başı `1..8` yaşayan gerçek asker sunucuda doğrulanır ve açık dünya bölge bonusları **hariç** (kalıcı koleksiyon, aktif Kral ve medeniyet askeri yetenekleri dahil) geçici savaş kopyaları oluşturulur. Gerçek asker/kaynak/ekipman/koleksiyon kaybı ve ekonomik PvP ödülü yoktur; yalnızca `PersistentProfile.duelStats` (`wins/losses/draws`) tekil olarak kaydedilir. `180 sn` süre sınırı (kalan HP oranı / beraberlik), teslim olma ve oturum/bağlantı iptali desteklenir.
- **G8.3 Ortak Dünya Bossu (`StoneGolem` — `WorldBossService`, *geçici değerler*):**
  - `ALLOW_WORLD_BOSSES_IN_PROD = false`. `StoneGolem` (`(0, 0.5, 144)`, `2500 HP`, `18` hasar, `2.5 sn`, `600 sn` respawn, `GolemQuake` `8 stud / 25 hasar / 1.5 sn` ön uyarı, `26 stud` takip sınırı). Yalnızca aktif Krallar ve gerçek açık dünya orduları katılır (sabit savunma kuleleri, güvenli köyler ve işçiler hariç; PvE-only). `20 sn` savaş dışı sıfırlamada can dolar ve katkı defteri temizlenir.
  - `BossSpawnGeneration` bazlı overkill'siz katkı (`EffectiveDamage`, `ActiveKingDamage`), min `%5` katkı eşiği, oransal ödül havuzu (`300W / 200S / 150F / 100G / 30 Shard / 200 XP`, yuvarlama havuzu aşamaz), XP yalnızca `ActiveKingDamage` oranından (otomatik asker savaşı `0 XP`), son vuruş normal mob ödülü yok, oyuncu bazlı `rewardId` + G6.4 uyumlu tek-oyuncu geri alma & `SavePlayer`/`VerifyAuthoritativeRecord` doğrulaması.
- **G9.4 Koleksiyon Tabanlı RNG Arena (`CollectionArena` — `DuelService`, *geçici değerler*):**
  - Mevcut `DuelService` ortak arena, davet, izole savaş ve cleanup altyapısı veri odaklı oyun modlarıyla (`ArmyDuel` varsayılan + `CollectionArena`) genişletilmiştir.
  - `ALLOW_RNG_ARENA_IN_PROD = false` (**ve** `ALLOW_PVP_IN_PROD = false` çift kapısı). Gerçek asker veya askeri bina (`Barracks`/`Stable`/`ArcheryRange`/`MageAcademy`) gerekmeden kalıcı `SoldierVariant` koleksiyonundan (her varyantın kendi Merge/Age kilidine uyarak) `1..8` asker ve `≤ 100` puan bütçesiyle (`ArenaCost = arenaCostOverride or ceil(BaseClassPoints × RarityMultiplier)`) geçici takım kurulur; aynı varyant tekrar edebilir, Shard/koleksiyon tüketilmez.
  - Savaş statları `ModifierService.GetSoldierEffectiveStats(..., { normalizedArena = true })` üzerinden **yalnızca Temel Sınıf + SoldierVariant** ile normalize edilir (Kral, Skill Tree, Bölge, PlayerLevel, Keep ve dünya etkileri hariç). Rakibin onaylanmamış takımı gizlidir.
  - Ekonomik ödül kesinlikle `0`'dır; yalnızca `PersistentProfile.arenaStats` (`arenaWins`, `arenaLosses`, `arenaDraws`, `arenaMatchesPlayed`) mod-bağlı `recentDuelIds` (`CollectionArena:<runId>`) tekilleştirmesiyle kaydedilir (ekonomik `recentRewardIds` hiç etkilenmez).

## 21. Onaylanan Geliştirme Sıralaması (G9.4 Sonrası)
1. ~~**P1.1..M3, G6–G8, G9.0–G9.4 (Kod + Offline Kontroller):**~~ Tamamlandı (`8/8` üretim güvenlik bayrağı kapalı).
2. **Kapsamlı Canlı Studio Play Doğrulama Oturumu (`docs/TEST_BACKLOG.md` — M3, G6, G7, G8, G9.2/G9.3, G9.4 kabul + tüm regresyon + 60 sn performans) & Denge Revizyonu** *(kullanıcı onayıyla başlatılacak)*.
3. **UI/UX, Mobil QA, Görsel Varlıklar & Yayımlanmış Cross-Server Teleport** *(kendiliğinden başlatılmayacak)*.
